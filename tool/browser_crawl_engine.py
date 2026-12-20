"""Bounded browser helpers for public, read-only educational search forms."""
import re
import time
import urllib.parse as u
import crawl_policy as policy
from crawl_education_search import Fetcher, AGENT

WEEK = 7 * policy.DAY
MAX_REQUESTS = 100
MAX_ACTIONS = 24
MAX_PDFS = 12

class StopCrawl(Exception):
    pass

class PublicBrowser:
    def __init__(self, browser, source, shared_state, deadline):
        self.source = source
        self.host = u.urlsplit(source["url"]).hostname
        self.deadline = deadline
        self.fetcher = Fetcher(deadline, shared_state)
        self.state = shared_state
        self.requests = self.actions = self.pdfs = 0
        self.stopped = False
        self.capture_request = None
        self.context = browser.new_context(user_agent=AGENT, accept_downloads=False,
                                           service_workers="block")
        self.context.route("**/*", self.route)
        self.page = self.context.new_page()
        self.page.on("response", self.response)
        self.page.set_default_timeout(5000)

    def close(self):
        self.context.close()

    def check(self):
        if self.stopped or time.monotonic() >= self.deadline or self.requests >= MAX_REQUESTS:
            raise StopCrawl("Request or time budget reached, or site unavailable")
        if policy.blocked_until(self.state, self.host) > time.time():
            raise StopCrawl("Host is in cooldown")

    def allowed(self, url):
        try:
            p = u.urlsplit(url)
            return (p.scheme == "https" and p.hostname == self.host and
                    p.port in (None,443) and not p.username and not p.password and
                    not re.search(r"(?:^|/)(?:login|signin|sign-in|register|admin|checkout|payment|captcha|logout)(?:/|$)",
                                  p.path, re.I))
        except ValueError:
            return False

    def route(self, route):
        request = route.request
        if (self.stopped or time.monotonic() >= self.deadline or
            self.requests >= MAX_REQUESTS or request.method not in ("GET","HEAD") or
            request.resource_type in ("image","font","media") or
            not self.allowed(request.url)):
            route.abort()
            return
        if not self.fetcher.permitted(request.url):
            route.abort()
            return
        self.requests += 1
        if self.capture_request is not None and self.capture_request(request):
            route.abort()
            return
        route.continue_()

    def response(self, response):
        if response.status in (403,429) and self.allowed(response.url):
            self.stopped = True
            policy.block(self.state, self.host, response.status,
                         response.headers.get("retry-after"), time.time())

    def guard_page(self):
        self.check()
        if not self.allowed(self.page.url):
            raise StopCrawl("Unexpected navigation")
        if self.page.locator('input[type=password], iframe[src*="captcha"], iframe[src*="recaptcha"], iframe[src*="hcaptcha"]').count():
            raise StopCrawl("Login or CAPTCHA detected")
        body = self.page.locator("body").inner_text(timeout=5000)[:10000]
        if re.search(r"verify (?:that )?you are human|access denied|too many requests|sign in to (?:continue|access)|captcha verification", body, re.I):
            raise StopCrawl("Access restriction detected")

    def settle(self):
        # Bounded settling; never wait indefinitely for analytics or polling.
        self.page.wait_for_timeout(1600)
        self.guard_page()

    def start(self):
        self.check()
        if not self.fetcher.permitted(self.source["url"]):
            raise StopCrawl("Robots policy does not allow the public page")
        self.page.goto(self.source["url"], wait_until="domcontentloaded", timeout=20000)
        self.settle()

    def action(self, callback):
        self.guard_page()
        if self.actions >= MAX_ACTIONS:
            raise StopCrawl("Form interaction budget reached")
        self.actions += 1
        self.page.wait_for_timeout(1500)
        self.check()
        callback()
        self.settle()

    def validate_pdf(self, url):
        self.check()
        if self.pdfs >= MAX_PDFS:
            raise StopCrawl("PDF validation budget reached")
        if not self.allowed(url) or not self.fetcher.permitted(url):
            return False
        self.pdfs += 1
        self.requests += 1
        try:
            body, kind = self.fetcher.request(url, 7, extra_headers={"Range":"bytes=0-7"})
            return body.startswith(b"%PDF-") and kind.split(";")[0].strip().lower() in (
                "application/pdf","application/octet-stream")
        except (OSError, ValueError):
            if policy.blocked_until(self.state, self.host) > time.time():
                self.stopped = True
                raise StopCrawl("PDF host denied access")
            return False
