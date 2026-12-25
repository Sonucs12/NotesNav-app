(() => {
  if (globalThis.__notesnavCapture) return;
  globalThis.__notesnavCapture = true;
    // Role, turn, and content selectors across standard, Free, and Work Mode ChatGPT layouts.
  const assistantSelector='[data-message-author-role="assistant"],[data-author-role="assistant"],[data-role="assistant"],[data-turn="assistant"],[data-testid="assistant-message"],[data-testid="assistant-turn"],[data-message-role="assistant"],[data-author="assistant"],[data-is-assistant-message="true"],[data-chatgpt-assistant-response],[data-turn-response="answer"],[data-markdown-text-style="assistant-message"],[data-dil-response]';
  const userSelector='[data-message-author-role="user"],[data-author-role="user"],[data-role="user"],[data-turn="user"],[data-testid="user-message"],[data-testid="user-turn"],[data-testid="user-message-content"],.user-message-bubble-color,.user-message-bubble,[data-message-role="user"],[data-author="user"],[data-is-user-message="true"],[data-testid^="user-message-"],[data-user-message-bubble="true"],[data-content-search-unit-key$=":user"],[data-transcript-key^="user-message-"]';
  const turnSelector='article,[data-testid^="conversation-turn"],[data-turn-id],[data-message-id],[data-turn],[data-turn-key],[data-content-search-turn-key],[data-transcript-key]';
  const contentSelector='.markdown,.prose,[data-testid="message-content"],[data-testid="assistant-message-content"],[data-response-body],[data-markdown-text-style="assistant-message"],[data-dil-response]';
  const replyBody='.markdown,.prose,[data-testid="assistant-message-content"],[data-response-body],[data-markdown-text-style="assistant-message"],[data-dil-response]';
  const editPrompt='[data-testid="edit-message-button"],[data-testid="edit-turn-action-button"],button[aria-label="Edit message" i],button[aria-label="Edit prompt" i]';
  const feedback='[data-testid="good-response-turn-action-button"],[data-testid="bad-response-turn-action-button"],[data-testid="read-aloud-turn-action-button"],[data-testid="feedback-turn-action-button"],[data-testid="rate-response-turn-action-button"],[data-testid="sources-turn-action-button"],[data-testid="citations-turn-action-button"],button[aria-label="Good response" i],button[aria-label="Bad response" i],button[aria-label="Read aloud" i],button[aria-label="Thumbs up" i],button[aria-label="Thumbs down" i],button[aria-label="Rate this response" i],button[aria-label="Rate response" i],button[aria-label="Give feedback" i],button[aria-label="Feedback" i],button[aria-label="Response feedback" i],button[aria-label="Sources" i],button[aria-label="View sources" i],button[title="Read aloud" i],[role="button"][aria-label="Good response" i]';

  // Cleanup preferences and chrome/activity/download patterns.
  const cleanup={labels:true,actions:true,users:false,hideInChat:false,removeActivity:true,keepSelection:true,keepMarkers:true,showOverlay:false};
  const cleanupKey='notesnav:chat-cleanup';
  const labelPattern=/^(?:(?:ChatGPT|Assistant|You)\s+(?:said|replied)\s*:?|(?:Worked|Thought|Thinking|Reasoned)\s+(?:for\s+)?\d+(?:\.\d+)?\s*(?:s|sec(?:onds?)?|m|min(?:utes?)?)(?:\s+\d+\s*s)?|(?:Thought|Thinking) for (?:a few seconds|a moment)|Thinking|Conversation(?: history)?)$/i;
  const labelSelectors='[data-testid="thinking-summary"],[data-testid="reasoning-summary"],[data-testid="thought-summary"],[data-testid="conversation-label"],[data-testid="message-author-label"]';
  const actionPattern=/^(?:copy(?: response| message)?|good response|bad response|share(?: response| message)?|read aloud|regenerate(?: response)?|retry(?: response)?|more actions|edit message|thumbs up|thumbs down|rate(?: this)? response|give feedback|(?:response )?feedback|(?:view |show |open )?(?:sources?|citations?|references?)|open in canvas)$/i;
  const actionTests=/^(?:copy-turn-action-button|good-response-turn-action-button|bad-response-turn-action-button|share-turn-action-button|read-aloud-turn-action-button|regenerate-turn-action-button|retry-turn-action-button|more-turn-action-button|edit-turn-action-button|feedback-turn-action-button|rate-turn-action-button|rate-response-turn-action-button|sources-turn-action-button|citations-turn-action-button|open-sources-button|canvas-turn-action-button)$/;
  const progressMarker='[data-notesnav-progress]';
  const thinkingSelector='[data-testid*="reasoning-content"],[data-testid*="thinking-content"]';
  const activitySelector='[data-testid*="tool-call"],[data-testid*="tool-result"],'+thinkingSelector;
  const resourceCardSelector='span[class*="group/resource-card"],div[class*="group/resource-card"]';
  const downloadFileHref=/^(?:sandbox:|blob:)|\/backend-api\/files\/|\/mnt\/data\//i;
  const downloadLinkText=/^Download\b.*\b(?:json|pdf|csv|xlsx?|docx?|pptx?|zip|tar|gz|txt|md|py|html?|xml|file|updated)\b/i;
  const standaloneFilename=/^[A-Za-z0-9][A-Za-z0-9._-]{2,}\.(?:json|pdf|csv|xlsx?|docx?|pptx?|zip|tar|gz|txt|md|py|html?|xml)$/i;

  // Content conversion selectors.
  const ignored='button, [role="button"], script, style, noscript, input, textarea, [aria-hidden="true"]:not(svg):not(.katex-html), [data-notesnav-ui]';
  const graphicSelector='svg,img,canvas,iframe,video,[role="img"],.mermaid,[data-testid*="diagram"],[data-testid*="chart"],[data-testid*="visualization"],[data-testid*="widget"],[data-testid*="artifact"]';

    // Open shadow roots are tracked incrementally: a full page scan is slow on long
  // chats, so only added nodes are searched, plus a rare complete rescan.
  const shadowHosts=new Set();
  let rootCache=null, fullScanAt=-Infinity;
  function collectShadows(start){
    const stack=[start];
    while(stack.length&&shadowHosts.size<100){
      const node=stack.pop();
      if(node.shadowRoot&&!shadowHosts.has(node)){shadowHosts.add(node);stack.push(node.shadowRoot);}
      for(const el of node.querySelectorAll('*'))
        if(el.shadowRoot&&!shadowHosts.has(el)){shadowHosts.add(el);stack.push(el.shadowRoot);}
    }
  }
  function roots(){
    if(rootCache)return rootCache;
    if(performance.now()-fullScanAt>5000){collectShadows(document);fullScanAt=performance.now();}
    const result=[document];
    for(const host of shadowHosts){
      if(host.isConnected&&host.shadowRoot)result.push(host.shadowRoot);else shadowHosts.delete(host);
    }
    return rootCache=result;
  }
  function all(selector,scopes=roots()){return scopes.flatMap(root=>Array.from(root.querySelectorAll(selector)));}
  function parent(el){return el?.parentElement || el?.getRootNode()?.host || null;}
  function closest(el,selector){for(let cur=el;cur;cur=parent(cur))if(cur.matches?.(selector))return cur;return null;}
  function isInside(el,container){for(let cur=el;cur;cur=parent(cur))if(cur===container)return true;return false;}
  function isUser(el){return !!closest(el,userSelector+',[data-notesnav-pdf-user]');}
  const elementOf=n=>n instanceof Element?n:n?.parentElement;
  const clean=s=>String(s||'').replace(/\u00a0/g,' ').trim();
  const nextFrame=()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve)));
  function getRect(el){
    const r=el.getBoundingClientRect();
    return {x:r.left,y:r.top,w:r.width,h:r.height,vw:innerWidth,vh:innerHeight};
  }
  function sameRect(a,b){
    return ['x','y','w','h','vw','vh'].every(key=>Math.abs(a[key]-b[key])<2);
  }

  // Some layouts use one article for both sides of the conversation.
  function hasSeparateReply(turn,prompt){
    return [...turn.querySelectorAll(replyBody)].some(body=>
      !isInside(body,prompt)&&!isInside(prompt,body)&&!closest(body,userSelector));
  }
  function responses(){
    const scopes=roots(), found=[];
    function add(el){
      if(!el||!el.isConnected||isUser(el)||el.querySelector(userSelector))return;
      if(found.some(x=>isInside(el,x)))return;
      for(let i=found.length-1;i>=0;i--)if(isInside(found[i],el))found.splice(i,1);
      found.push(el);
    }
    for(const el of all(assistantSelector,scopes))add(el);
    // New conversation layouts expose the role on a turn or its accessible heading.
    for(const turn of all(turnSelector,scopes)){
      if(isUser(turn)||turn.querySelector(userSelector))continue;
      const label=(turn.getAttribute('aria-label')||'').trim();
      const roleHeading=[...turn.querySelectorAll('h1,h2,h3,h4,h5,h6,[role="heading"]')].slice(0,3)
        .some(el=>/^(?:ChatGPT|Assistant)\s+(?:said|replied)\s*:?\s*$/i.test(el.textContent.trim()));
      const assistantAction=[...turn.querySelectorAll('button,[role="button"]')].some(btn=>{
        const hint=[btn.getAttribute('data-testid'),btn.getAttribute('aria-label'),btn.getAttribute('title')].filter(Boolean).join(' ');
        return /good.response|bad.response|thumbs.up|thumbs.down|read.aloud|regenerate|retry.response/i.test(hint);
      });
      if(/^(?:ChatGPT|Assistant)(?:\s+(?:said|response|message))?\s*:?\s*$/i.test(label)||roleHeading||assistantAction){
        const known=turn.querySelector(assistantSelector);
        add(known||turn.querySelector(contentSelector)||turn);
      }
    }
    // A response's markdown body is a useful fallback only in the conversation area;
    // do not treat arbitrary page text or an explicitly identified user turn as an answer.
    for(const el of all(replyBody,scopes)){
      if(!closest(el,'main,[role="main"],'+turnSelector)||isUser(el))continue;
      const turn=closest(el,turnSelector);
      if(closest(el,'nav,aside,form,pre,code,[data-notesnav-ui]'))continue;
      if(turn&&!turn.querySelector(userSelector)&&[...turn.querySelectorAll('button,[role="button"]')].some(btn=>/edit.message|edit.turn|edit.prompt/i.test([btn.getAttribute('aria-label'),btn.getAttribute('data-testid'),btn.getAttribute('title')].join(' '))))continue;
      add(el);
    }
    // Some conversation views group the feedback toolbar with a plain answer
    // body instead of providing a message role. Only use the adjoining body.
    if(cleanup.users){
      // A pasted console table and the response can both contain rich text.
      // Anchor on the identified prompt, never on the entire selected range.
      for(const prompt of all(hiddenUser,scopes)){
        for(let node=prompt,i=0;node&&i<6&&!node.matches('main,[role="main"],body');node=parent(node),i++){
          let body=node.nextElementSibling;
          while(body&&(body.matches('button,[role="button"]')||body.hasAttribute('data-notesnav-ui')||body.hasAttribute('data-notesnav-progress')||
            !body.textContent.trim()||(body.querySelector('button')&&!body.querySelector('p,h1,h2,h3,h4,table,pre'))))body=body.nextElementSibling;
          if(!body)continue;
          if(!body.matches('div,section,article')||isUser(body)||
            body.matches(editPrompt)||body.querySelector(userSelector+','+hiddenUser+','+editPrompt)||
            body.matches(assistantSelector+','+replyBody)||body.querySelector(assistantSelector+','+replyBody))break;
          // Require a structured answer, not an arbitrary neighbouring message.
          // Work Mode can wrap prose in divs and expose only the table or list tags.
          if(body.querySelector('table,ol,ul,pre,figure')||
            (body.querySelector('p')&&body.querySelector('h1,h2,h3,h4'))){
            if(!body.querySelector('input,textarea,form,[contenteditable="true"]'))add(body);
          }
          break;
        }
      }
      // Work-mode chats can expose a feedback toolbar without a message role.
      // Walk up through icon wrappers, stopping at the nearest answer body.
      const seen=new Set();
      for(const vote of all(feedback,scopes)){
        if(isUser(vote)||closest(vote,assistantSelector+',nav,aside,form,pre,code,[data-notesnav-ui]'))continue;
        for(let row=vote,i=0;row&&i<7&&!row.matches('main,[role="main"],body,'+turnSelector);row=parent(row),i++){
          if(seen.has(row))break;
          seen.add(row);
          const body=row.previousElementSibling;
          if(!body||body.matches('button,[role="button"]')||!body.textContent.trim())continue;
          if(body.querySelector('button,[role="button"]')&&!body.querySelector('p,h1,h2,h3,h4,ul,ol,pre,table'))continue;
          if(body.matches('div,section,article')&&body.querySelector('p,h1,h2,h3,h4,ul,ol,pre,table')&&
            !body.matches(assistantSelector+','+replyBody)&&
            !body.querySelector(turnSelector+','+assistantSelector+','+userSelector+','+replyBody+','+hiddenUser+','+editPrompt+',form,textarea,[contenteditable="true"]'))add(body);
          break;
        }
      }
      // A thinking summary such as "Worked for 1m 25s" is followed by the answer,
      // even before its feedback toolbar appears. Take only the adjoining body.
      for(const status of all('button,[role="button"],summary,'+labelSelectors,scopes)){
        if(isUser(status)||closest(status,'nav,aside,form,pre,code,[data-notesnav-ui]')||!labelPattern.test(clean(status.textContent)))continue;
        for(let node=status,i=0;node&&i<5&&!node.matches('main,[role="main"],body,'+turnSelector);node=parent(node),i++){
          let body=node.nextElementSibling;
          while(body&&(body.hasAttribute('data-notesnav-ui')||body.hasAttribute('data-notesnav-progress')))body=body.nextElementSibling;
          if(!body||body.matches('button,[role="button"]')||!body.textContent.trim())continue;
          if(!body.matches('div,section,article')||isUser(body)||body.matches(editPrompt)||
            !body.querySelector('p,h1,h2,h3,h4,ul,ol,pre,table')||
            body.querySelector(userSelector+','+hiddenUser+','+editPrompt+',form,textarea,[contenteditable="true"]'))break;
          add(body);
          break;
        }
      }
    }
    return found.sort((a,b)=>a.compareDocumentPosition(b)&Node.DOCUMENT_POSITION_PRECEDING?1:-1);
  }
  function saveCleanup(){
    // Persist preferences only. No chat text or images are stored here.
    try{localStorage.setItem(cleanupKey,JSON.stringify(cleanup));}catch{}
    try{sessionStorage.setItem(cleanupKey,JSON.stringify(cleanup));}catch{}
  }
  for(const storage of ['localStorage','sessionStorage']){
    try{
      const stored=JSON.parse(window[storage].getItem(cleanupKey));
      if(!stored)continue;
      for(const key of Object.keys(cleanup))if(typeof stored[key]==='boolean')cleanup[key]=stored[key];
      if(storage==='sessionStorage')saveCleanup();
      break;
    }catch{}
  }
  function chromeLabel(el){
    if(!(el instanceof Element)||el.closest('pre,code,math,.katex'))return false;
    if(el.matches(labelSelectors))return true;
    return !el.closest(contentSelector)&&el.matches('h1,h2,h3,h4,h5,h6,[role="heading"],.sr-only,span,p,div,button,[role="button"]')&&
      el.childElementCount<=1&&el.textContent.length<100&&labelPattern.test(el.textContent.trim());
  }
  function chromeAction(el){
    if(!el.matches('button,[role="button"]')||el.closest('pre,code,.cm-editor'))return false;
    return actionTests.test(el.getAttribute('data-testid')||'')||
      actionPattern.test((el.getAttribute('aria-label')||el.getAttribute('title')||'').trim());
  }
  function standaloneDownloadContainer(node){
    if(isUser(node)||closest(node,'nav,aside,form,pre,code,[data-notesnav-ui]'))return null;
    if(node.querySelector('p,h1,h2,h3,h4,h5,h6,ul,ol,table,pre,figure,blockquote'))return null;
    const label=clean(node.textContent);
    if(!label)return null;
    const href=(node.getAttribute('href')||'').trim();
    const isDownload=node.hasAttribute('download')||downloadFileHref.test(href)||
      downloadLinkText.test(label)||standaloneFilename.test(label);
    if(!isDownload)return null;
    let target=node;
    for(let cur=parent(node);cur&&!cur.matches('main,[role="main"],body,article,section,[data-message-author-role]');cur=parent(cur)){
      if(cur.matches('h1,h2,h3,h4,h5,h6,ul,ol,li,table,thead,tbody,tr,td,th,pre,figure'))break;
      if(cur.querySelector('h1,h2,h3,h4,h5,h6,ul,ol,table,pre,figure'))break;
      if(clean(cur.textContent)!==label)break;
      target=cur;
    }
    return target;
  }
  function isUselessDownloadBlock(block){
    if(block?.type!=='paragraph')return false;
    const text=clean(block.text||'');
    return downloadLinkText.test(text)||standaloneFilename.test(text);
  }
  function filterUselessBlocks(result){
    if(!cleanup.removeActivity||!Array.isArray(result?.blocks))return result;
    return {...result,blocks:result.blocks.filter(block=>!isUselessDownloadBlock(block))};
  }
  // ChatGPT's own conversation data says which messages are final answers. It only
  // adds to the page-based detection: if it cannot be read, nothing changes.
  // Off in the normal build. The separate "API" build flips this on.
  const conversationData=false;
  let apiHidden=null,apiLoadedAt=0,apiConversation='';
  async function loadConversationFilter(){
    const id=(location.pathname.match(/\/c\/([0-9a-f]{8}-[0-9a-f-]{27})/i)||[])[1];
    if(!id){apiHidden=null;apiConversation='';return;}
    if(id===apiConversation&&performance.now()-apiLoadedAt<3000)return;
    apiConversation=id;apiLoadedAt=performance.now();
    try{
      const session=await (await fetch('/api/auth/session',{credentials:'include',signal:AbortSignal.timeout(4000)})).json();
      if(!session?.accessToken)throw Error('no session');
      const headers={Authorization:'Bearer '+session.accessToken};
      const device=document.cookie.match(/(?:^|;\s*)oai-did=([^;]+)/)?.[1];
      if(device)headers['oai-device-id']=device;
      const res=await fetch('/backend-api/conversation/'+id,{credentials:'include',headers,signal:AbortSignal.timeout(6000)});
      if(!res.ok)throw Error('conversation '+res.status);
      const data=await res.json();
      const hidden=new Set();
      let assistant=0,final=0;
      for(const node of Object.values(data?.mapping||{})){
        const msg=node?.message;
        if(msg?.author?.role!=='assistant'||typeof msg.id!=='string')continue;
        assistant++;
        const type=msg.content?.content_type,channel=msg.channel;
        const answer=(!msg.recipient||msg.recipient==='all')&&['text','multimodal_text'].includes(type)&&
          (!channel||channel==='final')&&!msg.metadata?.is_visually_hidden_from_conversation;
        if(answer)final++;else hidden.add(msg.id);
      }
      // Ignore a result that would hide every answer.
      apiHidden=assistant&&final?hidden:null;
    }catch{apiHidden=null;}
  }
  function markProgress(){
    const nextContent=node=>{let next=node?.nextElementSibling;while(next?.hasAttribute('data-notesnav-ui'))next=next.nextElementSibling;return next;};
    const blocks=new Map(all(activitySelector).map(el=>[el,'Tool activity']));
    for(const card of all(resourceCardSelector)){
      if(isUser(card)||closest(card,'nav,aside,form,pre,code,[data-notesnav-ui]'))continue;
      blocks.set(card,'File card');
    }
    for(const node of all('a,button,[role="button"],[role="link"],[data-d-component="pressable"],[data-d-text-decoration="underline-dotted"],p,span,div')){
      if(node.matches('p,span,div')&&!node.matches('[role="link"],[data-d-component="pressable"],[data-d-text-decoration="underline-dotted"]')&&node.childElementCount>3)continue;
      const target=standaloneDownloadContainer(node);
      if(target)blocks.set(target,'Download link');
    }
    const toolSummary=/^(Searched the web|Used |Inspected |Extracted |Ran |Opened |Listed )/i;
    for(const status of all('button,[role="button"],summary,'+labelSelectors)){
      const title=clean(status.textContent);
      if(!/^(Worked|Thought|Thinking|Reasoned)\b/i.test(title)||!labelPattern.test(title)||isUser(status))continue;
      blocks.set(closest(status,'details')||status,title);
      for(let row=status,i=0;row&&i<4&&!row.matches('main,[role="main"],body');row=parent(row),i++){
        const first=nextContent(row);
        if(!first||isUser(first))continue;
        if(!first.querySelector('h1,h2,h3,h4,table,pre')&&(first.matches(activitySelector)||first.querySelector(activitySelector)||toolSummary.test(clean(first.textContent)))){
          for(let item=first;item;item=nextContent(item)){
            if(isUser(item)||item.querySelector('h1,h2,h3,h4,table,pre')||
              !(item.matches(activitySelector)||item.querySelector(activitySelector)||toolSummary.test(clean(item.textContent))))break;
            blocks.set(item,'Tool activity');
          }
          break;
        }
        const update=first;
        const activity=nextContent(update);
        if(!update||!activity||!update.querySelector('p')||update.querySelector('h1,h2,h3,h4,table,ul,ol,pre,figure'))continue;
        if(activity.matches(activitySelector)||activity.querySelector(activitySelector)||
          toolSummary.test(clean(activity.textContent))){
          blocks.set(update,'Progress update');
          for(let item=activity;item;item=nextContent(item)){
            if(isUser(item)||item.querySelector('h1,h2,h3,h4,table,pre')||
              !(item.matches(activitySelector)||item.querySelector(activitySelector)||toolSummary.test(clean(item.textContent))))break;
            blocks.set(item,'Tool activity');
          }
          break;
        }
      }
    }
    if(apiHidden?.size){
      for(const el of all('[data-message-id]')){
        if(apiHidden.has(el.getAttribute('data-message-id'))&&!el.querySelector('[data-message-id]')&&!isUser(el))
          blocks.set(el,'Not a final answer');
      }
    }
    for(const node of all(progressMarker))if(!blocks.has(node)){
      node.removeAttribute('data-notesnav-progress');
      node.removeAttribute('data-notesnav-hide-activity');
    }
    for(const node of blocks.keys()){
      node.toggleAttribute('data-notesnav-progress',true);
      node.toggleAttribute('data-notesnav-hide-activity',cleanup.removeActivity);
    }
    return blocks;
  }
  function excludedContent(el,includeActivity=false){
    return el instanceof Element&&((cleanup.users&&isUser(el))||
      (cleanup.labels&&chromeLabel(el))||(!includeActivity&&cleanup.removeActivity&&el.matches(progressMarker))||el.hasAttribute('data-notesnav-pdf-user'));
  }
  const cleanupStyle=document.createElement('style');
  cleanupStyle.setAttribute('data-notesnav-ui','');
  // PDF markers are present even when chat styling is disabled.
  const chatCleanupStyle=document.createElement('style');
  chatCleanupStyle.setAttribute('data-notesnav-ui','');
  chatCleanupStyle.media='not all';
  chatCleanupStyle.textContent='[data-notesnav-pdf-label],[data-notesnav-pdf-action],[data-notesnav-pdf-user],[data-notesnav-progress][data-notesnav-hide-activity]{display:none!important}';
  cleanupStyle.textContent='::highlight(notesnav-marked){background-color:rgba(35,181,145,.23)}';
  document.head.append(cleanupStyle,chatCleanupStyle);
  // Clear markers left by older versions on an already open conversation.
  const legacyMarkers=['data-notesnav-hidden-user','data-notesnav-hide-label','data-notesnav-hide-action'];
  document.documentElement.removeAttribute('data-notesnav-hide-in-chat');
  for(const attr of legacyMarkers)for(const el of all('['+attr+']'))el.removeAttribute(attr);
  const hiddenUser='[data-notesnav-pdf-user]';
  const turnBox='article,section[data-turn-id],[data-testid^="conversation-turn-"]:not([data-testid="conversation-turn-content"]),[role="article"]';
  // Some chats have no author attributes, only an end-aligned speech bubble
  // followed by a copy control. Never classify a diagram by its color alone.
  const inferredBubbles=new WeakSet();
  function unlabelledBubbles(){
    const candidates=new Set();
    const protectedContent=assistantSelector+',.markdown,pre,code,figure,table,blockquote,nav,aside,form,[contenteditable="true"],[data-notesnav-ui]';
    const copy='button[aria-label^="Copy" i],button[title^="Copy" i],[data-testid="copy-turn-action-button"]';
    // Pasted tables/code need not have a pre-wrap span or a copy action.
    for(const rich of all('main table,main pre,[role="main"] table,[role="main"] pre')){
      if(closest(rich,assistantSelector+',.markdown,nav,aside,form,[data-notesnav-ui]'))continue;
      for(let node=parent(rich),i=0;node&&i<6&&!node.matches('main,[role="main"]');node=parent(node),i++){
        if(node.matches('div,section'))candidates.add(node);
      }
    }
    for(const el of all('.whitespace-pre-wrap,[class*="rounded-"],[style*="border-radius"],'+hiddenUser+','+copy)){
      if(closest(el,protectedContent)||!closest(el,'main,[role="main"],'+turnSelector))continue;
      if(el.matches(copy)){
        // Look at the content immediately before the action row, even when
        // the application uses generated CSS class names.
        for(let row=el,i=0;row&&i<4;row=parent(row),i++){
          const prev=row.previousElementSibling;
          if(prev&&!prev.matches('button,[role="button"]')){
            candidates.add(prev);
            if(prev.lastElementChild)candidates.add(prev.lastElementChild);
            break;
          }
        }
      }else if(el.matches('.whitespace-pre-wrap')){
        for(let node=el,i=0;node&&i<4;node=parent(node),i++)candidates.add(node);
      }else candidates.add(el);
    }
    const result=[];
    for(const node of candidates){
      if(!node.matches('div,section,p,span')||closest(node,protectedContent)||
        node.querySelector(assistantSelector+',.markdown,figure,'+turnSelector)||!node.textContent.trim())continue;
      const rich=node.querySelector('pre,table');
      if(!rich&&node.querySelector('button'))continue;
      if(rich&&node.querySelector('button[aria-label="Good response" i],button[aria-label="Bad response" i]'))continue;
      const style=getComputedStyle(node);
      if(!(parseFloat(style.borderTopLeftRadius)>=10)||
        /^(transparent|rgba\([^)]*,\s*0\))$/.test(style.backgroundColor))continue;
      const wrapper=parent(node);
      if(!wrapper)continue;
      const layout=getComputedStyle(wrapper);
      const aligned=/^(flex-end|end)$/.test(style.alignSelf)||
        /^(flex-end|end)$/.test(layout.flexDirection.startsWith('column')?layout.alignItems:layout.justifyContent)||
        node.matches('.ml-auto,.ms-auto,.self-end')||wrapper.matches('.items-end,.justify-end');
      const r=node.getBoundingClientRect(),w=wrapper.getBoundingClientRect();
      const right=r.width>0&&r.left-w.left>12&&w.right-r.right<r.left-w.left-8;
      const plain=node.matches('.whitespace-pre-wrap')||node.querySelector('.whitespace-pre-wrap')||style.whiteSpace==='pre-wrap';
      const actions=node.nextElementSibling||wrapper.nextElementSibling;
      const hasCopy=actions&&(actions.matches(copy)||actions.querySelector(copy));
      if((aligned||right||inferredBubbles.has(node))&&(plain||hasCopy||rich)){
        inferredBubbles.add(node);
        result.push(node);
      }
    }
    return result;
  }
  function userBoxes(){
    const boxes=new Set();
    // The prompt and its uploaded files can be siblings under one turn.
    function add(el,inferred=false){
      const turn=closest(el,turnBox)||closest(el,turnSelector);
      if(turn&&!turn.matches(assistantSelector)&&!turn.querySelector(assistantSelector)&&
        !(turn.querySelector(userSelector)&&hasSeparateReply(turn,el))){
        boxes.add(turn);
      }else if(!inferred)boxes.add(el);
    }
    for(const el of all(userSelector))add(el);
    for(const bubble of unlabelledBubbles()){
      const turn=closest(bubble,turnBox);
      // A shared thread container can hold several answers. Keep those intact.
      if(turn&&!turn.querySelector(assistantSelector+',.markdown')&&turn.textContent.trim()===bubble.textContent.trim()){
        boxes.add(turn);
      }else{
        boxes.add(bubble);
        const uploads=bubble.previousElementSibling;
        if(uploads&&!uploads.textContent.trim()&&uploads.querySelector('img')&&
          !uploads.matches(assistantSelector+',.markdown')&&!uploads.querySelector(assistantSelector+',.markdown'))boxes.add(uploads);
      }
    }
    // Some layouts expose authorship only in the accessible turn heading
    // or the edit-prompt action. Don't infer it from alignment or prose.
    for(const el of all('h5,h6,.sr-only,[role="heading"],[data-testid="message-author-label"],[aria-label="You said" i],[aria-label="You said:" i],button[aria-label],[data-testid="edit-message-button"],[data-testid="edit-turn-action-button"]')){
      if(closest(el,contentSelector+',pre,code,nav,aside,[data-notesnav-ui]'))continue;
      const label=(el.getAttribute('aria-label')||el.textContent).trim();
      if(/^you said\s*:?$/i.test(label)||el.matches('[data-testid="edit-message-button"],[data-testid="edit-turn-action-button"]')||
        (el.matches('button')&&/^edit (?:message|prompt)$/i.test(label)))add(el,true);
    }
    return boxes;
  }
  function syncUserBoxes(){
    const next=cleanup.users?userBoxes():new Set();
    for(const el of all(hiddenUser))if(!next.has(el))el.removeAttribute('data-notesnav-pdf-user');
    for(const el of next)if(!el.hasAttribute('data-notesnav-pdf-user'))el.setAttribute('data-notesnav-pdf-user','');
  }
  function applyCleanup(){
    chatCleanupStyle.media=cleanup.hideInChat?'all':'not all';
    syncUserBoxes();
    const groups=[
      ['data-notesnav-pdf-label',cleanup.labels,()=>all(labelSelectors+',h1,h2,h3,h4,h5,h6,[role="heading"],.sr-only,span,p,div,button,[role="button"]').filter(el=>(!!closest(el,turnSelector)||el.matches('button,[role="button"]'))&&chromeLabel(el))],
      ['data-notesnav-pdf-action',cleanup.actions,()=>all('button,[role="button"]').filter(el=>chromeAction(el)&&(!!closest(el,turnSelector)||el.matches(feedback)||
        [parent(el),parent(parent(el))].some(row=>row&&!row.matches('body,main,[role="main"]')&&
          row.querySelector(feedback)&&!row.querySelector('p,article,pre,table'))))]
    ];
    for(const [attr,enabled,find] of groups){
      const next=new Set(enabled?find():[]);
      for(const el of all('['+attr+']'))if(!next.has(el))el.removeAttribute(attr);
      for(const el of next)if(!el.hasAttribute(attr))el.setAttribute(attr,'');
    }
  }
  // A visual note card may be rendered as HTML rather than a literal SVG.
  // Preserve the card as a graphic instead of flattening its paragraphs.
  function visualCard(el){
    if(!el.isConnected||!el.matches('div,section,figure,blockquote')||
      closest(el,'nav,aside,form,table,.katex,math,button,[data-notesnav-ui]')||
      el.matches(assistantSelector+','+userSelector+','+contentSelector+','+turnSelector)||
      el.querySelector('button,input,textarea,iframe,table,[data-notesnav-ui],'+assistantSelector+','+userSelector))return false;
    if(!el.querySelector('p,ul,ol,h2,h3,h4')||!clean(el.textContent))return false;
    const style=getComputedStyle(el);
    const bg=style.backgroundColor;
    if(!bg||bg==='transparent'||/^rgba\([^)]*,\s*0(?:\.0+)?\)$/.test(bg))return false;
    const outline=['Top','Right','Bottom','Left'].some(side=>
      parseFloat(style['border'+side+'Width'])>0 &&
      !['none','hidden'].includes(style['border'+side+'Style']) &&
      !/^(transparent|rgba\([^)]*,\s*0(?:\.0+)?\))$/.test(style['border'+side+'Color']));
    if(!outline)return false;
    const rect=el.getBoundingClientRect();
    return rect.width>=100&&rect.height>=40;
  }
  function graphicNode(el){
    if(!(el instanceof Element)||(!el.matches(graphicSelector)&&!visualCard(el))||el.matches(ignored))return false;
    if(closest(el,'.katex,math,button,[data-notesnav-ui]'))return false;
    if(el.isConnected){
      const rect=el.getBoundingClientRect();
      if(rect.width<40||rect.height<30)return false;
    }
    return true;
  }
  function graphicChildren(root){
    return [...root.querySelectorAll(graphicSelector+',div,section,figure,blockquote')].filter(el=>graphicNode(el)&&
      ![...ancestors(el,root)].some(graphicNode));
  }
  function outerGraphic(el){
    let result=null;
    for(let cur=el;cur;cur=parent(cur)){
      if(graphicNode(cur))result=cur;
      if(cur.matches?.(assistantSelector)||cur.matches?.('main,[role="main"]'))break;
    }
    return result;
  }
  // SVG documents from code blocks and data URLs are kept as SVG, never inserted as HTML.
  function sourceSvg(raw){
    if(typeof raw!=='string'||raw.length>1_900_000||!/^\s*(?:<\?xml[^>]*>\s*)?<svg[\s>]/i.test(raw)||/<!DOCTYPE|<!ENTITY/i.test(raw))return null;
    const parsed=new DOMParser().parseFromString(raw,'image/svg+xml');
    const root=parsed.documentElement;
    if(root.localName!=='svg'||parsed.querySelector('parsererror')||
      root.querySelector('foreignObject,script,iframe,object,embed,animate,animateTransform,set'))return null;
    for(const node of [root,...root.querySelectorAll('*')]){
      for(const attr of [...node.attributes]){
        if(/^on/i.test(attr.name))node.removeAttribute(attr.name);
        else if(/(?:^|:)href$/i.test(attr.name)&&!attr.value.startsWith('#'))return null;
        else if(/url\s*\(/i.test(attr.value)&&/url\s*\(\s*['"]?(?!#)[^'")\s]/i.test(attr.value))return null;
      }
      if(node.localName==='style'&&/@import|url\s*\(\s*['"]?(?!#)[^'")\s]/i.test(node.textContent))return null;
    }
    root.setAttribute('xmlns','http://www.w3.org/2000/svg');
    return new XMLSerializer().serializeToString(root);
  }
  function svgData(raw){
    if(!/^data:image\/svg\+xml[;,]/i.test(raw||''))return null;
    try{
      const comma=raw.indexOf(',');
      const payload=raw.slice(comma+1);
      const svg=/;base64/i.test(raw.slice(0,comma))?
        new TextDecoder().decode(Uint8Array.from(atob(payload),x=>x.charCodeAt(0))):decodeURIComponent(payload);
      return sourceSvg(svg);
    }catch{return null;}
  }
  function* ancestors(el,stop){
    for(let cur=parent(el);cur&&cur!==stop;cur=parent(cur))yield cur;
  }
  const codeSelector='pre,.cm-editor,.cm-content,.view-lines,[data-code-block],[data-testid="code-block"],[data-testid="codeblock"],.code-block,code[class*="language-"],code[data-language],div.whitespace-pre.font-mono,div.whitespace-pre-wrap.font-mono,div[data-code-content],div[data-language]:not(:has(pre,.cm-content,.view-lines)),[role="code"],.highlight-source-code';
  const displaySelector='.katex-display,math[display="block"],mjx-container[display="true"],[data-math-style="display"],[data-type="block-math"]';
  const lineSelector='.cm-line,.view-line,[data-line],.code-line';
  function readCode(node) {
    const body=node.querySelector('.cm-content,.view-lines,pre code,[data-code-content]')||node.querySelector('pre,code')||node;
    const copy=body.cloneNode(true);
    copy.querySelectorAll('button,[role="button"],.cm-gutters,.line-numbers-rows,.line-number,.cm-widgetBuffer,[data-notesnav-ui],.cm-gap,script,style').forEach(n=>n.remove());
    const lines=[...copy.querySelectorAll(lineSelector)].filter(el=>!el.parentElement?.closest(lineSelector));
    const valueOf=el=>{
      if(el.childNodes.length===1&&el.firstChild.nodeName==='BR')return '';
      el.querySelectorAll('br').forEach(br=>br.replaceWith('\n'));
      return el.textContent;
    };
    const parts=lines.length?lines:[...copy.children].filter(n=>n.tagName==='DIV');
    const value=(parts.length?parts.map(valueOf).join('\n'):valueOf(copy)).replace(/\u00a0/g,' ').replace(/\r\n?/g,'\n').trimEnd();
    const header=node.querySelector('[data-language],.code-header,header,[class*="language-label"]');
    let language='';
    for(const el of [body,node,header,body.closest('[data-language]')]){
      if(!el)continue;
      language=el.getAttribute('data-language')||el.getAttribute('data-lang')||[...el.classList].find(c=>c.startsWith('language-'))?.slice(9);
      if(language)break;
    }
    let candidate=node.previousElementSibling;
    for(let outer=node.parentElement,level=0;outer&&level<4&&!languageLabel(candidate);outer=outer.parentElement,level++){
      if(outer.matches('article,main,.markdown,.prose')||outer.querySelectorAll('pre,.cm-content,.view-lines').length>1)break;
      candidate=outer.previousElementSibling;
    }
    const label=languageLabel(header)||languageLabel(node.firstElementChild!==body&&!node.firstElementChild?.contains(body)?node.firstElementChild:null)||languageLabel(candidate);
    language=(language||label||'text').toLowerCase();
    if(language==='plain text')language='text';
    return {value,language,incomplete:!!body.querySelector('.cm-gap')};
  }
  function languageLabel(el){
    if(!el||el.textContent.length>120||el.matches('pre,code,p,h1,h2,h3,h4,article,li,.cm-line,.view-line'))return '';
    const copy=el.cloneNode(true);
    copy.querySelectorAll('svg,button,[role="button"],[aria-hidden=true]').forEach(n=>n.remove());
    const label=clean(copy.textContent);
    return /^(?:plain text|text|output|python\d*|javascript|typescript|java|c[+#]*|cpp|csharp|html|css|sql|php|rust|go|ruby|kotlin|swift|json|bash|shell|powershell|xml|yaml|dart|r|scala|matlab|latex|markdown|jsx|tsx|lua|perl|haskell|dockerfile|assembly|pseudocode)$/i.test(label)?label:'';
  }
  function isCodeHeader(node){
    const next=node.nextElementSibling;
    return next&&(next.matches(codeSelector)||next.querySelector('.cm-content,.view-lines,pre'))&&languageLabel(node);
  }
  function formulaSource(node){
    return math(node)||node.getAttribute('data-latex')||node.getAttribute('data-tex')||
      node.querySelector('[data-latex]')?.getAttribute('data-latex')||clean(node.querySelector('.katex-html')?.textContent||node.textContent);
  }
  // Native MathML lacks the original TeX annotation on some pages.
  function mathML(node){
    if(node.nodeType===Node.TEXT_NODE)return node.nodeValue.trim();
    if(!(node instanceof Element))return '';
    const args=[...node.children].map(mathML);
    const [a='',b='',c='']=args;
    const group=value=>'{'+value+'}';
    switch(node.localName){
      case 'annotation':case 'annotation-xml':return '';
      case 'semantics':return a;
      case 'mfrac':return '\\frac'+group(a)+group(b);
      case 'msqrt':return '\\sqrt'+group(args.join(' '));
      case 'mroot':return '\\sqrt['+b+']'+group(a);
      case 'msup':case 'mover':return group(a)+'^'+group(b);
      case 'msub':case 'munder':return group(a)+'_'+group(b);
      case 'msubsup':case 'munderover':return group(a)+'_'+group(b)+'^'+group(c);
      case 'mtable':return '\\begin{matrix}'+args.join('\\\\')+'\\end{matrix}';
      case 'mtr':return args.join('&');
      case 'mtext':return '\\text{'+node.textContent.replace(/[{}\\]/g,'')+'}';
      default:return args.length?args.join(' '):node.textContent.trim();
    }
  }
  function math(el) {
    const annotation = el.querySelector('annotation[encoding="application/x-tex"]');
    if(annotation)return annotation.textContent.trim();
    const native=el.matches('math')?el:el.querySelector('math');
    return native?mathML(native):'';
  }
  function inline(node) {
    if (node.nodeType === Node.TEXT_NODE) return node.nodeValue;
    if (!(node instanceof Element) || (node.matches(ignored)||excludedContent(node))) return '';
    if (node.matches('.katex, .katex-display, math')) return math(node) || clean(node.textContent);
    if (graphicNode(node)) return '';
    if (node.tagName === 'BR') return '\n';
    const text = [...node.childNodes].map(inline).join('');
    if (node.matches('strong,b')) return '**' + text + '**';
    if (node.matches('code')) return '\x60' + text + '\x60';
    if (node.tagName === 'SUP') return '^{' + text + '}';
    if (node.tagName === 'SUB') return '_{' + text + '}';
    return text;
  }
  function safeSvg(el) {
    const rect = el.getBoundingClientRect();
    if (rect.width < 40 || rect.height < 30) return null;
    const clone = el.cloneNode(true);
    const source = [el, ...el.querySelectorAll('*')];
    const copies = [clone, ...clone.querySelectorAll('*')];
    const allowed = ['fill','fill-opacity','stroke','stroke-width','stroke-opacity','stroke-linecap','stroke-linejoin','stroke-dasharray','font-family','font-size','font-weight','font-style','text-anchor','dominant-baseline','opacity','color','display','visibility','paint-order','vector-effect','stop-color','stop-opacity'];
    const localRef = /^url\(["']?#[-\w:.]+["']?\)$/;
    for (let i=0;i<source.length;i++) {
      const original = source[i], copy = copies[i];
      const style = getComputedStyle(original);
      copy.removeAttribute('style');
      for (const name of allowed) {
        const value = style.getPropertyValue(name);
        if (value && (!value.includes('url(') || localRef.test(value))) copy.style.setProperty(name,value);
      }
      for (const attr of [...copy.attributes]) {
        if (/^on/i.test(attr.name) || ((/href$/i.test(attr.name)) && !attr.value.startsWith('#')) ||
          (/url\(/i.test(attr.value) && attr.name !== 'style' && !localRef.test(attr.value))) copy.removeAttribute(attr.name);
      }
    }
    if (clone.querySelector('foreignObject, image')) return null; // screenshot preserves HTML and embedded-image SVGs
    clone.querySelectorAll('script,style,a,animate,animateTransform,set,iframe,object,embed').forEach(n=>n.remove());
    clone.setAttribute('xmlns','http://www.w3.org/2000/svg');
    clone.setAttribute('width',String(Math.round(rect.width)));
    clone.setAttribute('height',String(Math.round(rect.height)));
    if (!clone.hasAttribute('viewBox')) clone.setAttribute('viewBox','0 0 '+rect.width+' '+rect.height);
    return new XMLSerializer().serializeToString(clone);
  }
  function compactCanvas(canvas) {
    const png=canvas.toDataURL('image/png');
    if(png.length<=1_950_000)return png;
    const pixels=canvas.getContext('2d').getImageData(0,0,canvas.width,canvas.height).data;
    let opaque=true;
    for(let i=3;i<pixels.length;i+=4){if(pixels[i]!==255){opaque=false;break;}}
    const resized=document.createElement('canvas');
    for(const scale of [1,.8,.6,.4]){
      resized.width=Math.max(1,Math.round(canvas.width*scale));
      resized.height=Math.max(1,Math.round(canvas.height*scale));
      resized.getContext('2d').drawImage(canvas,0,0,resized.width,resized.height);
      const data=opaque?resized.toDataURL('image/jpeg',.9):resized.toDataURL('image/png');
      if(data.length<=1_950_000)return data;
    }
    throw Error('Graphic is too large. Crop a smaller area.');
  }
  function raster(el) {
    try {
      const w=el.naturalWidth || el.width, h=el.naturalHeight || el.height;
      if (!w || !h) return null;
      const scale=Math.min(1,1600/Math.max(w,h));
      const c=document.createElement('canvas'); c.width=Math.max(1,Math.round(w*scale)); c.height=Math.max(1,Math.round(h*scale));
      c.getContext('2d').drawImage(el,0,0,c.width,c.height);
      return compactCanvas(c);
    } catch { return null; }
  }
  const styledTags='h1,h2,h3,h4,h5,h6,p,blockquote,ul,ol,li';
  // Store measurements, never the source page's HTML, CSS rules or font URLs.
  function textMetrics(el){
    if(!el?.isConnected)return;
    const cs=getComputedStyle(el);
    const px=v=>Math.round((parseFloat(v)||0)*100)/100;
    const size=px(cs.fontSize);
    if(!size)return;
    const previous=el.previousElementSibling;
    const gap=previous?el.getBoundingClientRect().top-previous.getBoundingClientRect().bottom:NaN;
    return {size,leading:px(cs.lineHeight)||null,bold:parseInt(cs.fontWeight,10)>=600,
      before:Math.max(px(cs.marginTop),Number.isFinite(gap)&&gap>=0&&gap<=64?px(gap):0),
      after:px(cs.marginBottom)};
  }
  function listMetrics(list,live){
    const style=textMetrics(live(list));
    if(!style)return;
    const rows=[];
    function visit(group,depth){
      const source=live(group);
      const ordered=group.tagName==='OL';
      let number=Number(group.getAttribute('start'))||1;
      let last=null;
      for(const li of group.children){
        if(li.tagName!=='LI')continue;
        const original=live(li);
        const current=original?.isConnected?original:source;
        if(li.hasAttribute('value'))number=Number(li.getAttribute('value'));
        const own=[...li.childNodes].filter(n=>!n.matches?.('ul,ol')).map(inline).join('');
        const text=clean(own);
        if(text&&current?.isConnected){
          const cs=getComputedStyle(current);
          const item=textMetrics(current.querySelector(':scope > p')||current);
          const indent=current.getBoundingClientRect().left-live(list).getBoundingClientRect().left+(parseFloat(cs.paddingLeft)||0);
          const gap=last?current.getBoundingClientRect().top-last.getBoundingClientRect().bottom:0;
          rows.push({text,depth,number:ordered?number:null,marker:cs.listStyleType,indent:Math.round(indent),
            gap:Math.max(0,Math.round(gap)),size:item?.size,leading:item?.leading});
          last=current;
        }
        number++;
        for(const child of li.children)if(child.matches('ul,ol'))visit(child,depth+1);
      }
    }
    visit(list,0);
    return {...style,rows};
  }
  // Rendered graphics are resolved from live DOM nodes, never detached clones.
  // Jobs stay at their exact positions in the block stream until resolved.
  function convert(root, originalGraphics=new Map(),includeActivityRoot=false) {
    const blocks=[], warnings=[], jobs=[];
    const live=node=>originalGraphics.get(node)||node;
    function add(b,node){
      if(blocks.length>=500)throw Error('Too many blocks in a capture. Select a smaller section.');
      const style=node&&(b.items?listMetrics(node,live):textMetrics(live(node)));
      if(style)b.chatStyle=style;
      blocks.push(b);
    }
    function graphic(el) {
      const live=originalGraphics.get(el)||el;
      if(!graphicNode(live))return;
      const tag=live.tagName.toLowerCase();
      const caption=clean(live.getAttribute('aria-label')||live.alt||'')||undefined;
      let src=null;
      if(live.isConnected){
        if(tag==='svg')src=safeSvg(live);
        else if(tag==='img')src=svgData(live.currentSrc||live.src)||raster(live);
        else if(tag==='canvas'||tag==='video')src=raster(live);
      }
      if(!src&&tag==='img'&&/^data:image\/(?:png|jpe?g|webp);base64,/i.test(live.src))src=live.src;
      if(src&&src.length<=1_950_000){add({type:'image',src,caption,sourceLabel:caption,width:.95});return;}
      if(live.isConnected&&jobs.length<20){
        const placeholder={type:'image',src:'',caption,sourceLabel:caption,width:.95};
        add(placeholder);jobs.push({element:live,placeholder});
      }else warnings.push('A graphic could not be extracted. Use Capture visible graphic for it.');
    }
    function children(node){
      if(node.shadowRoot)return [...node.shadowRoot.childNodes];
      if(node.tagName==='SLOT')return node.assignedNodes({flatten:true});
      return [...node.childNodes];
    }
    function collectCode(node){
      const {value,language,incomplete}=readCode(node);
      if(incomplete)warnings.push('The code editor hid some lines. Check the captured code against the original.');
      if(!value)return;
      const svg=sourceSvg(value);
      if(svg){add({type:'image',src:svg,width:.95});return;}
      const last=blocks.at(-1);
      const marked=last?.type==='paragraph'&&/^(output|result|console output)\s*:?$/i.test(last.text.replace(/\*/g,'').trim());
      const previous=marked?blocks.at(-2):last;
      if((marked||language==='output')&&previous?.type==='code'&&!previous.output){
        if(marked)blocks.pop();
        previous.output=value;
      }else if(language==='math'||(['tex','latex'].includes(language)&&/^(?:\\begin\{(?:[bpvBV]?matrix|align\*?|aligned|cases|array|equation\*?)\}|\\\[|\$\$)/.test(value.trim()))){
        add({type:'formula',lines:[value]});
      }else add({type:'code',language,code:value});
    }
    function walk(node) {
      if (node.nodeType===Node.TEXT_NODE) {const t=clean(node.nodeValue);if(t)add({type:'paragraph',text:t},node.parentElement);return;}
      if (!(node instanceof Element) || (node.matches(ignored)||excludedContent(node))) return;
      const tag=node.tagName.toLowerCase();
      if(node.matches(codeSelector)||(tag==='code'&&(/\n/.test(node.textContent)||node.querySelector('br,'+lineSelector)))){collectCode(node);return;}
      if(isCodeHeader(node))return;
      if(node.matches('[data-d-component="row"]')&&node.children.length>1&&[...node.children].every(c=>c.matches('[data-d-component="badge"]'))){
        const labels=[...node.children].map(c=>clean(c.textContent)).filter(Boolean);
        if(labels.length)add({type:'paragraph',text:labels.join(' · ')},node);
        return;
      }
      if(tag==='p'&&!node.querySelector('code,.katex,math')){
        const raw=node.textContent.trim();
        if(/^(\$\$[\s\S]+\$\$|\\\[[\s\S]+\\\]|\\begin\{(\w+\*?)\}[\s\S]+\\end\{\2\})$/.test(raw)){
          add({type:'formula',lines:[raw]});return;
        }
      }
      if(node.matches(displaySelector)){const t=formulaSource(node);if(t)add({type:'formula',lines:[t]});return;}
      const hasDisplay=el=>el.matches(displaySelector+','+codeSelector)||el.querySelector(displaySelector+','+codeSelector)||
        (el.matches('.katex,math')&&/\\(?:begin|[dt]?frac|sqrt|lim|i+nt|sum|prod|binom|overset|underset)\b/.test(math(el)));
      if(node.matches('p,blockquote,li')&&[...node.children].some(hasDisplay)){
        let pending='';
        const flush=()=>{const text=clean(pending);if(text)add({type:'paragraph',text},node);pending='';};
        for(const child of node.childNodes){
          if(child instanceof Element&&hasDisplay(child)){
            flush();
            if(child.matches('.katex,math')&&math(child))add({type:'formula',lines:[math(child)]});
            else walk(child);
          }else pending+=inline(child);
        }
        flush();return;
      }
      if(node.matches('ul,ol')&&node.querySelector(displaySelector+','+codeSelector)){
        for(const item of node.children)walk(item);
        return;
      }
      if(tag==='p'&&node.children.length===1&&node.firstElementChild.matches('.katex,math')&&clean(node.textContent)===clean(node.firstElementChild.textContent)){
        const t=formulaSource(node.firstElementChild);if(t)add({type:'formula',lines:[t]});return;
      }
      if(tag==='figcaption'){
        const text=clean(inline(node));
        if(text)add({type:'paragraph',text,figureCaption:true});
        return;
      }
      if (graphicNode(originalGraphics.get(node)||node)) {graphic(node);return;}
      if(node.matches('svg,img,canvas,iframe,video'))return;
      if (/^h[1-6]$/.test(tag)) {const t=clean(inline(node)).replace(/\*\*/g,'');if(t)add({type:'heading',level:Math.min(4,Number(tag[1])),text:t},node);return;}
      if (tag==='table') {
        const rows=[...node.rows].map(r=>[...r.cells].map(c=>clean(inline(c))));
        if(rows.length)add({type:'table',headers:rows[0],rows:rows.slice(1)});
        return;
      }
      if (tag==='ul'||tag==='ol') {
        const items=[...node.children].filter(n=>n.tagName==='LI').map(n=>clean(inline(n))).filter(Boolean);
        if(items.length)add({type:tag==='ul'?'bullets':'numbered',items,...(tag==='ol'?{start:Math.max(1,Number(node.getAttribute('start'))||1)}:{})},node);
        return;
      }
      if (tag==='p'||tag==='blockquote'||node.matches('.katex,math')) {
        const t=clean(inline(node));
        const graphics=graphicChildren(node);
        // A line break after an inline image can introduce its caption.
        const imageFirst=graphics.length===1&&[...node.childNodes].find(n=>clean(n.textContent)||n.contains(graphics[0]))?.contains(graphics[0]);
        if(t&&!imageFirst)add({type:'paragraph',text:t},node);
        for(const g of graphics)graphic(g);
        if(t&&imageFirst)add({type:'paragraph',text:t},node);
        return;
      }
      // Preserve contiguous inline text without collecting controls or duplicate paragraphs.
      const complex=node.shadowRoot||node.tagName==='SLOT'||node.querySelector('p,div,h1,h2,h3,h4,h5,h6,ul,ol,table,'+codeSelector+','+displaySelector+','+graphicSelector);
      if(!complex&&!originalGraphics.has(node)){const t=clean(inline(node));if(t)add({type:'paragraph',text:t},node);return;}
      for(const child of children(node))walk(child);
    }
    if(excludedContent(root,includeActivityRoot))return {blocks,warnings,jobs};
    if(root.matches(codeSelector+','+displaySelector))walk(root);
    else if(graphicNode(originalGraphics.get(root)||root))graphic(root);
    else for(const n of children(root))walk(n);
    if(JSON.stringify(blocks).length>8_000_000)throw Error('Capture is too large. Select a smaller section.');
    return {blocks,warnings:[...new Set(warnings)],jobs};
  }
  let capturing=false;
  function scrollSnapshot(el){
    const saved=[];
    for(let cur=parent(el);cur;cur=parent(cur)){
      if(cur.scrollHeight>cur.clientHeight+1||cur.scrollWidth>cur.clientWidth+1)
        saved.push([cur,cur.scrollLeft,cur.scrollTop]);
    }
    const doc=document.scrollingElement;
    if(doc&&!saved.some(([x])=>x===doc))saved.push([doc,doc.scrollLeft,doc.scrollTop]);
    return saved;
  }
  function unobscured(el,rect){
    // Do not accidentally collect another element, sticky toolbar or neighboring chat.
    const frame=el.tagName==='IMG'?el.closest('[data-d-component="image"]')||el:el;
    const pad=Math.min(6,rect.w/4,rect.h/4);
    return [[rect.x+pad,rect.y+pad],[rect.x+rect.w-pad,rect.y+pad],
      [rect.x+pad,rect.y+rect.h-pad],[rect.x+rect.w-pad,rect.y+rect.h-pad],
      [rect.x+rect.w/2,rect.y+rect.h/2]].every(([x,y])=>{
        let hit=document.elementFromPoint(x,y);
        while(hit?.shadowRoot?.elementFromPoint){
          const inner=hit.shadowRoot.elementFromPoint(x,y);
          if(!inner||inner===hit)break;hit=inner;
        }
        return !!hit&&(isInside(hit,el)||isInside(hit,frame));
      });
  }
  // Keep the user's live ranges intact. Suppress only their painted selection
  // and our controls until the browser has finished reading the screen.
  let takingScreenshot=false;
  async function cleanScreenshot(read){
    if(takingScreenshot)throw Error('Another graphic capture is running.');
    const displays=all('[data-notesnav-ui]').map(n=>[n,n.style.visibility]);
    const sheet=new CSSStyleSheet();
    sheet.replaceSync('*::selection{background-color:transparent!important;color:currentColor!important;text-shadow:none!important}');
    const scopes=roots().filter(root=>root.adoptedStyleSheets);
    takingScreenshot=true;
    try{
      for(const root of scopes)root.adoptedStyleSheets=[...root.adoptedStyleSheets,sheet];
      CSS.highlights?.delete('notesnav-marked');
      displays.forEach(([n])=>n.style.visibility='hidden');
      await nextFrame();
      return await read();
    }finally{
      takingScreenshot=false;
      for(const root of scopes)root.adoptedStyleSheets=root.adoptedStyleSheets.filter(s=>s!==sheet);
      displays.forEach(([n,visibility])=>n.style.visibility=visibility);
      highlightMarks();
    }
  }
  function captureViewport(){
    return cleanScreenshot(()=>globalThis.__notesnavAndroid.screenshot());
  }
  if(globalThis.notesNavSheet)globalThis.notesNavSheet.captureViewport=captureViewport;
  async function waitForImage(el,timeout=5000){
    if(el.tagName!=='IMG')return;
    if(!el.complete){
      await new Promise(resolve=>{
        const done=()=>{clearTimeout(timer);el.removeEventListener('load',done);el.removeEventListener('error',done);resolve();};
        const timer=setTimeout(done,timeout);
        el.addEventListener('load',done,{once:true});
        el.addEventListener('error',done,{once:true});
      });
    }
    if(el.complete&&el.naturalWidth>0&&el.decode){try{await el.decode();}catch{}}
  }
  async function screenshotGraphic(el){
    if(!el.isConnected||document.visibilityState!=='visible')throw Error('Graphic is not on the active page.');
    const url=location.href;
    const saved=scrollSnapshot(el);
    try{
      el.scrollIntoView({block:'center',inline:'nearest',behavior:'instant'});
      await waitForImage(el);
      await nextFrame();
      const rect=getRect(el);
      if(rect.w<40||rect.h<30||rect.x<0||rect.y<0||rect.x+rect.w>rect.vw+1||rect.y+rect.h>rect.vh+1)
        throw Error('Graphic does not fit in the viewport. Zoom out or use manual crop.');
      if(!unobscured(el,rect))throw Error('Graphic is covered by another element.');
      const reply=await globalThis.__notesnavAndroid.screenshot();
      if(!reply?.ok||!reply.data)throw Error(reply?.error||'Click the NotesNav toolbar icon to enable screenshots.');
      if(!el.isConnected||location.href!==url||document.visibilityState!=='visible'||!sameRect(rect,getRect(el))||!unobscured(el,rect))
        throw Error('Page changed during capture. Try again.');
      const image=new Image();image.src=reply.data;await image.decode();
      if(!el.isConnected||location.href!==url||!sameRect(rect,getRect(el))||!unobscured(el,rect))throw Error('Graphic moved during capture.');
      const sx=image.naturalWidth/rect.vw,sy=image.naturalHeight/rect.vh;
      if(Math.abs(sx-sy)>Math.max(.08,sx*.05))throw Error('Screenshot viewport changed.');
      const w=rect.w*sx,h=rect.h*sy,scale=Math.min(1,1800/Math.max(w,h));
      const canvas=document.createElement('canvas');
      canvas.width=Math.max(1,Math.round(w*scale));canvas.height=Math.max(1,Math.round(h*scale));
      canvas.getContext('2d').drawImage(image,rect.x*sx,rect.y*sy,w,h,0,0,canvas.width,canvas.height);
      return compactCanvas(canvas);
    }finally{
      for(const [node,x,y] of saved)if(node.isConnected)node.scrollTo({left:x,top:y,behavior:'instant'});
    }
  }
  async function finishCapture(result){
    if(result.jobs?.length)await cleanScreenshot(async()=>{
      for(const job of result.jobs){
        try{job.placeholder.src=await screenshotGraphic(job.element);}
        catch(error){result.warnings.push('Graphic not captured: '+(error.message||String(error)));}
      }
    });
    const blocks=result.blocks.filter(b=>b.type!=='image'||b.src);
    if(JSON.stringify(blocks).length>8_000_000)throw Error('Capture is too large. Select a smaller section.');
    return {blocks,warnings:[...new Set(result.warnings)]};
  }
  async function captureOnce(producer){
    if(capturing)throw Error('Another graphic capture is running.');
    capturing=true;
    try{
      if(conversationData&&cleanup.removeActivity)await loadConversationFilter();
      markProgress();return await finishCapture(producer());
    }
    finally{capturing=false;}
  }
  function content(el){return el;}
  function preview(el){
    const copy=el.cloneNode(true);
    copy.querySelectorAll(ignored).forEach(n=>n.remove());
    return clean(copy.textContent).slice(0,130);
  }
  // Explicit text collection is independent of automatic assistant detection.
  // This also supports new layouts and manually selected prompt text.
  const forbidden='input,textarea,[contenteditable="true"],nav,aside,[data-notesnav-ui]';
  const blocked=el=>closest(el,'input,textarea,nav,aside,[data-notesnav-ui]')||
    (closest(el,forbidden)&&!closest(el,'.cm-content,.view-lines'));
  let savedSelection=null,savedPage='';
  function readSelection(){
    const selections=[window.getSelection()];
    const shadowRoots=roots().slice(1);
    for(const root of shadowRoots){try{if(root.getSelection)selections.push(root.getSelection());}catch{}}
    for(const selection of selections){
      const text=selection?.toString().trim();
      if(!text)continue;
      let range=null;
      try{
        if(selection.getComposedRanges&&shadowRoots.length){
          const composed=selection.getComposedRanges({shadowRoots})[0];
          if(composed&&composed.startContainer.getRootNode()===composed.endContainer.getRootNode()){range=document.createRange();range.setStart(composed.startContainer,composed.startOffset);range.setEnd(composed.endContainer,composed.endOffset);}
        }
      }catch{range=null;}
      try{
        if((!range||range.collapsed)&&selection.rangeCount)range=selection.getRangeAt(0).cloneRange();
      }catch{}
      const anchor=elementOf(selection.anchorNode),focus=elementOf(selection.focusNode);
      if(blocked(anchor)||blocked(focus))continue;
      // Selection text omits hidden nodes and can differ from raw KaTeX and SVG text.
      // Keep the DOM structure when the browser supplies a usable range.
      if(range&&(range.collapsed||!range.startContainer.isConnected||!range.endContainer.isConnected))range=null;
      if(range&&(
        blocked(elementOf(range.startContainer))||blocked(elementOf(range.endContainer))))continue;
      return {range,text};
    }
    return null;
  }
  function rememberSelection(){
    const value=readSelection();
    if(!value)return null;
    savedSelection=value;savedPage=location.href;
    return value;
  }
  // Intersect the selection with each reply. Never copy the gaps between
  // answers: they can contain prompts without any author or bubble attributes.
  function selectedReplies(value){
    const result={blocks:[],jobs:[],warnings:[]};
    const range=value.range;
    const replies=responses();
    // Work Mode can render the final answer outside the progress message wrapper.
    // Recover selected answer blocks after the status, preserving the range edges.
    const root=range.startContainer.getRootNode();
    const boundary=userSelector+','+hiddenUser;
    const skip='nav,aside,form,footer,details,[hidden],[inert],[role="dialog"],[contenteditable="true"],[data-notesnav-ui]';
    let inAnswer=false;
    const statusSelector='button,[role="button"],summary,'+labelSelectors;
    const blocks='p,h1,h2,h3,h4,h5,h6,table,ul,ol,pre,blockquote,figure';
    for(const node of root.querySelectorAll(boundary+','+statusSelector+','+blocks)){
      if(node.matches(boundary)){inAnswer=false;continue;}
      if(isUser(node)||closest(node,skip))continue;
      if(node.matches(statusSelector)){
        const title=clean(node.textContent);
        if((/^(Worked|Thought|Thinking|Reasoned)\b/i.test(title)&&labelPattern.test(title))||/^(?:ChatGPT|Assistant)\s+(?:said|replied)\s*:?$/i.test(title))inAnswer=true;
        continue;
      }
      if(!inAnswer||!range.intersectsNode(node)||excludedContent(node)||
        node.querySelector(boundary)||replies.some(reply=>isInside(node,reply)||isInside(reply,node)))continue;
      replies.push(node);
    }
    // A final response section may be a sibling of an explicitly authored prompt.
    for(const prompt of root.querySelectorAll(userSelector)){
      const turn=closest(prompt,turnBox)||closest(prompt,turnSelector)||prompt;
      const next=turn.nextElementSibling;
      if(!next?.matches('article,section')||!range.intersectsNode(next)||
        isUser(next)||next.querySelector(boundary)||closest(next,skip)||
        !next.querySelector(blocks)||replies.some(reply=>isInside(next,reply)||isInside(reply,next)))continue;
      replies.push(next);
    }
    replies.sort((a,b)=>a.compareDocumentPosition(b)&Node.DOCUMENT_POSITION_PRECEDING?1:-1);
    for(const reply of replies){
      if(reply.getRootNode()!==range.startContainer.getRootNode()||!range.intersectsNode(reply))continue;
      if(closest(reply,'[hidden],nav,aside,form,[data-notesnav-ui]'))continue;
      const clip=document.createRange();
      if(reply.matches(blocks))clip.selectNode(reply);
      else clip.selectNodeContents(reply);
      if(range.compareBoundaryPoints(Range.START_TO_START,clip)>0)
        clip.setStart(range.startContainer,range.startOffset);
      if(range.compareBoundaryPoints(Range.END_TO_END,clip)<0)
        clip.setEnd(range.endContainer,range.endOffset);
      if(clip.collapsed)continue;
      const part=convertSelection({...value,range:clip,text:' '});
      for(const key of Object.keys(result))result[key].push(...part[key]);
    }
    return result;
  }
  function selectionResult(value){
    if(cleanup.removeActivity)markProgress();
    applyCleanup();
    if(cleanup.users){
      // Refresh before cloning, even if the last turn arrived before the next paint.
      if(!value?.marked)syncUserBoxes();
      if(!value?.range||value.range.collapsed)throw Error('Select the text again so your messages can be excluded.');
      const common=elementOf(value.range.commonAncestorContainer);
      if(closest(common,hiddenUser+','+userSelector))return {blocks:[],jobs:[],warnings:[]};
      return filterUselessBlocks(selectedReplies(value));
    }
    return filterUselessBlocks(convertSelection(value));
  }
  function convertSelection(value){
    if(value?.range&&closest(elementOf(value.range.commonAncestorContainer),['[data-notesnav-ui]','[hidden]',...(cleanup.labels?['[data-notesnav-pdf-label]']:[]),...(cleanup.actions?['[data-notesnav-pdf-action]']:[]),...(cleanup.removeActivity?[progressMarker]:[])].join(',')))return {blocks:[],jobs:[],warnings:[]};
    if(!value?.text)throw Error('Highlight text on the ChatGPT page, then click Add selection.');
    if(value.range){
      try{
        const range=value.range;
        const context=elementOf(range.commonAncestorContainer);
        const formula=context?.closest(displaySelector+',.katex,math');
        if(formula&&formulaSource(formula))return {blocks:[{type:'formula',lines:[formulaSource(formula)]}],jobs:[],warnings:[]};
        const code=context?.closest(codeSelector);
        if(code){
          const block=code.cloneNode(false);
          block.append(range.cloneContents());
          const wrapper=document.createElement('div');
          block.setAttribute('data-language',readCode(code).language);
          wrapper.append(block);
          return convert(wrapper);
        }
        const startGraphic=outerGraphic(elementOf(range.startContainer));
        const endGraphic=outerGraphic(elementOf(range.endContainer));
        if(startGraphic&&startGraphic===endGraphic)return convert(startGraphic);
        // Include the whole graphic when a selection begins or ends inside its labels.
        const expanded=range.cloneRange();
        const startMath=elementOf(range.startContainer)?.closest(displaySelector+',.katex');
        const endMath=elementOf(range.endContainer)?.closest(displaySelector+',.katex');
        if(startMath)expanded.setStartBefore(startMath);
        if(endMath)expanded.setEndAfter(endMath);
        if(startGraphic)expanded.setStartBefore(startGraphic);
        if(endGraphic)expanded.setEndAfter(endGraphic);
        const container=document.createElement('div');
        const fragment=expanded.cloneContents();
        // cloneContents omits the enclosing paragraph for a selection inside it.
        const commonElement=elementOf(expanded.commonAncestorContainer);
        const enclosing=commonElement?.closest('p,h1,h2,h3,h4,h5,h6,ul,ol,li');
        const styleRoot=enclosing?.closest('ul,ol')||enclosing;
        if(styleRoot){
          let contents=fragment;
          for(let el=commonElement;el;el=el.parentElement){
            const wrapper=el.cloneNode(false);
            wrapper.append(contents);contents=wrapper;
            if(el===styleRoot)break;
          }
          container.append(contents);
        }else container.append(fragment);
        // Match selected clone graphics to their original live nodes in document order.
        const common=elementOf(expanded.commonAncestorContainer);
        const originals=common?graphicChildren(common).filter(el=>expanded.intersectsNode(el)):[];
        // Detached HTML cards have no computed style. Match clones to the live
        // elements, including cards, before conversion.
        const copies=[...container.querySelectorAll(graphicSelector+',div,section,figure,blockquote')];
        const mapping=new Map();
        const signature=el=>[el.tagName,el.id,el.getAttribute('src')||'',el.getAttribute('data-testid')||'',el.getAttribute('role')||'',el.getAttribute('class')||'',clean(el.textContent)].join('|');
        let cursor=0;
        for(const copy of copies){
          const index=originals.findIndex((el,i)=>i>=cursor&&signature(el)===signature(copy));
          if(index>=0){mapping.set(copy,originals[index]);cursor=index+1;}
        }
        // Partial first and last blocks still inherit typography from the live selection.
        const scope=styleRoot||common;
        if(scope){
          const sources=[...(scope.matches(styledTags)?[scope]:[]),...scope.querySelectorAll(styledTags)]
            .filter(el=>expanded.intersectsNode(el));
          let index=0;
          for(const copy of container.querySelectorAll(styledTags)){
            while(index<sources.length&&sources[index].tagName!==copy.tagName)index++;
            if(index<sources.length)mapping.set(copy,sources[index++]);
          }
        }
        // ChatGPT can hide a layout wrapper from assistive technology while
        // its reply remains rendered. A display:contents wrapper has no box.
        const wrappers='div[aria-hidden="true"],article[aria-hidden="true"],section[aria-hidden="true"],span[aria-hidden="true"]';
        const liveWrappers=[...common.querySelectorAll(wrappers)].filter(el=>expanded.intersectsNode(el));
        container.querySelectorAll(wrappers).forEach((copy,i)=>{
          const live=liveWrappers[i];
          if(!live||live.closest('.katex,math,button,pre,code,.sr-only,[hidden],[data-notesnav-ui]'))return;
          const body=contentSelector+','+styledTags+',pre,table,'+displaySelector+','+graphicSelector;
          if(!copy.querySelector(body)&&!copy.matches(contentSelector))return;
          const rendered=el=>el.getBoundingClientRect().height>1&&getComputedStyle(el).visibility==='visible';
          if(rendered(live)||[...live.querySelectorAll(body)].some(rendered))copy.removeAttribute('aria-hidden');
        });
        const omittedProgress=cleanup.removeActivity&&!!container.querySelector(progressMarker);
        if(omittedProgress)container.querySelectorAll(progressMarker).forEach(el=>el.remove());
        // Prune whole turns and hidden cleanup elements before converting nested content.
        const removeSelectors=['[data-notesnav-ui]','[hidden]'];
        if(cleanup.users)removeSelectors.push(hiddenUser,userSelector);
        if(cleanup.labels)removeSelectors.push('[data-notesnav-pdf-label]');
        if(cleanup.actions)removeSelectors.push('[data-notesnav-pdf-action]');
        const omitted=container.querySelectorAll(removeSelectors.join(','));
        omitted.forEach(el=>el.remove());
        if(value.marked){
          container.querySelectorAll('nav,aside,footer,form,[role="navigation"],[contenteditable="true"]').forEach(el=>el.remove());
        }
        const result=convert(container,mapping);
        if(value.marked||cleanup.users||omittedProgress||omitted.length)return result;
        if(result.blocks.length||container.querySelector('[data-notesnav-pdf-label]'))return result;
      }catch(error){
        if(value.marked||cleanup.users)throw error;
        console.warn("NotesNav could not convert the selected DOM",error);
      }
    }
    return {blocks:value.text.split(/\n\s*\n/).filter(Boolean).map(text=>({type:'paragraph',text})),
      warnings:['Collected as plain text because rich selection was unavailable.'],jobs:[]};
  }
  function selectedRange(){
    const live=rememberSelection();
    if(live)return live;
    if(savedPage===location.href&&savedSelection?.text)return savedSelection;
    throw Error('Highlight text on the ChatGPT page first. If selection is unavailable, copy it and use Paste copied text.');
  }
  function makeButton(label){
    const host=document.createElement('span');host.setAttribute('data-notesnav-ui','');
    const shadow=host.attachShadow({mode:'closed'});
    const button=document.createElement('button');button.type='button';button.textContent=label;
    button.setAttribute('aria-label',label);
    Object.assign(button.style,{font:'600 12px/1.4 system-ui,sans-serif',padding:'6px 10px',borderRadius:'8px',
      color:'#e5faf5',background:'#173d36',border:'1px solid #44776a',cursor:'pointer',
      whiteSpace:'nowrap',boxShadow:'none',userSelect:'none'});
    // Prevent focus changes from collapsing the live selection, but allow the click.
    button.addEventListener('mousedown',e=>{e.preventDefault();e.stopPropagation();});
    if(globalThis.notesNavSheet)Object.assign(button.style,{fontSize:'14px',minHeight:'44px',padding:'9px 14px'});
    shadow.append(button);
    return {host,button};
  }
  async function collect(button,producer,label,sourceKey=''){
    if(button.disabled)return;
    button.disabled=true;button.title='';button.textContent='Adding…';
    let next=label;
    try{
      const result=await captureOnce(producer);
      if(sourceKey)result.sourceKey=sourceKey;
      if(button===pdfBtn)result.generate=true;
      if(!result.blocks.length)throw Error(cleanup.users?'No reply found in this selection. Select an assistant answer and try again.':'No supported content found.');
      const answer=await (globalThis.notesNavSheet?.add(result)??chrome.runtime.sendMessage({scope:'notesnav-inline',result}));
      if(!answer?.ok)throw Error(answer?.error||'Open the NotesNav side panel first.');
      next='✓ Added';
      return true;
    }catch(e){
      next='Try again';
      button.title=String(e.message||e);
      // Show the reason in the button itself, without blocking ChatGPT.
      if(/receiving end|message port|side panel/i.test(button.title))next='Open NotesNav first';
    }finally{
      button.textContent=next;
      if(button===addBtn||button===pdfBtn||button===floating.button){button.textContent=label;button.disabled=false;}
      else setTimeout(()=>{button.textContent=label;button.disabled=false;},1600);
    }
  }
  let scheduled=false;
  const addedNodes=[];
  const observer=new MutationObserver(records=>{
    let relevant=false;
    for(const r of records){
      for(const n of r.addedNodes)if(n.nodeType===1){relevant=true;if(addedNodes.length<500)addedNodes.push(n);}
      if(!relevant)for(const n of r.removedNodes)if(n.nodeType===1){relevant=true;break;}
    }
    if(scheduled||!relevant)return;
    scheduled=true;requestAnimationFrame(()=>{scheduled=false;rootCache=null;
      for(const n of addedNodes.splice(0))if(n.isConnected)collectShadows(n);applyCleanup();markProgress();observeRoots();scheduleLines();if(savedPage&&savedPage!==location.href)clearSelection();});
  });
  observer.observe(document.body,{childList:true,subtree:true});
  for(const host of all('[data-notesnav-thinking-button],[data-notesnav-reply-button]'))host.remove();
  markProgress();
  // Some clients mount the conversation in an open shadow root after document_idle.
  const observeRoots=()=>{for(const root of roots().slice(1))observer.observe(root,{childList:true,subtree:true});};
  observeRoots();
  const floating=makeButton('+ Add selection');
  floating.host.setAttribute('data-notesnav-selection','');
  // The selection action is anchored to the viewport, not the selection rectangle.
  // Long selections can move completely offscreen while the user scrolls.
  Object.assign(floating.host.style,{display:'none',position:'fixed',zIndex:'2147483647',
    right:'64px',top:'min(80px, 15vh)',margin:'0'});
  if(globalThis.notesNavSheet)floating.host.style.zIndex='2147483646';
  document.body.append(floating.host);
  function showSelectionActions(visible){
    floating.host.style.display=(visible&&cleanup.showOverlay)?'block':'none';
    menu.classList.toggle('selection',visible);
    if(!whole&&!marks.length){
      pdfBtn.hidden=!visible;
      pdfBtn.disabled=busyAdding;
    }
  }
  function clearSelection(clearNative=false){
    savedSelection=null;savedPage='';showSelectionActions(false);
    if(clearNative){
      window.getSelection()?.removeAllRanges();
      for(const root of roots().slice(1)){try{root.getSelection?.()?.removeAllRanges();}catch{}}
    }
  }
  function updateFloating(){
    if(marks.length||whole){showSelectionActions(false);return;}
    if(savedPage&&savedPage!==location.href){clearSelection();return;}
    // A focus change can collapse the browser selection; retain our saved range.
    const value=rememberSelection()||savedSelection;
    showSelectionActions(!!value?.text);
  }
  let selectionFrame=0;
  function scheduleSelection(){cancelAnimationFrame(selectionFrame);selectionFrame=requestAnimationFrame(updateFloating);}
  document.addEventListener('selectionchange',scheduleSelection);
  document.addEventListener('pointerup',scheduleSelection);
  document.addEventListener('keyup',e=>{
    if(e.key==='Escape'){expand(false);clearSelection(true);return;}
    scheduleSelection();
  });
  // Fixed positioning needs no per-scroll layout calculation or DOM scan.
  function onScrollbar(e){
    const root=document.documentElement;
    if(e.clientX>=root.clientWidth||e.clientY>=root.clientHeight)return true;
    const target=e.target instanceof Element?e.target:null;
    if(!target)return false;
    const rect=target.getBoundingClientRect();
    return (target.offsetWidth>target.clientWidth&&e.clientX>=rect.left+target.clientLeft+target.clientWidth)||
      (target.offsetHeight>target.clientHeight&&e.clientY>=rect.top+target.clientTop+target.clientHeight);
  }
  let touchStart=null;
  document.addEventListener('pointerdown',e=>{
    if(e.button!==0||onScrollbar(e)||e.composedPath().some(n=>n instanceof Element&&n.hasAttribute('data-notesnav-ui')))return;
    if(e.pointerType==='touch'){touchStart={x:e.clientX,y:e.clientY,id:e.pointerId};return;}
    clearSelection();
  },true);
  document.addEventListener('pointerup',e=>{
    if(touchStart?.id!==e.pointerId)return;
    const tap=Math.hypot(e.clientX-touchStart.x,e.clientY-touchStart.y)<8;
    touchStart=null;
    if(tap&&!readSelection())clearSelection();
  },true);
  document.addEventListener('pointercancel',()=>{touchStart=null;});
  floating.button.addEventListener('click',e=>{
    e.preventDefault();e.stopPropagation();
    void submitCapture(floating.button);
  });

  // Keep live anchors in the conversation. Scrolling only measures the marked nodes.
  const controller=document.createElement('div');
  controller.setAttribute('data-notesnav-controller','');
  controller.setAttribute('data-notesnav-ui','');
  controller.style.cssText='all:initial;position:fixed;inset:0;pointer-events:none;z-index:2147483645';
  const tools=controller.attachShadow({mode:'closed'});
  const css=new CSSStyleSheet();
  css.replaceSync(`
    *{box-sizing:border-box;user-select:none;-webkit-user-select:none}
    [hidden]{display:none!important}
    button,output{font:600 13px/1.3 system-ui;color:#f4fffc;background:#153e37;border:1px solid #528b7f;border-radius:12px;padding:9px 13px}
    button{pointer-events:auto;cursor:pointer;min-height:44px;touch-action:manipulation}
    button:hover,button:focus-visible{background:#216657}
    button:disabled{opacity:.65}
    aside{position:absolute;top:0;left:0;width:44px;height:44px;z-index:2}
    #toggle{position:relative;width:44px;height:44px;border-radius:50%;padding:0;touch-action:none;cursor:grab;box-shadow:0 2px 9px #0002}
    #toggle:active{cursor:grabbing}
    #toggle::before,#toggle::after{content:"";position:absolute;top:50%;left:50%;width:18px;height:2px;border-radius:2px;background:currentColor;transform:translate(-50%,-50%) rotate(var(--a))}
    #toggle{--a:0deg}
    #toggle[aria-expanded=true]{--a:45deg}
    #toggle::after{transform:translate(-50%,-50%) rotate(calc(var(--a) + 90deg))}
    nav{position:absolute;display:grid;grid-template-columns:minmax(0,1fr);gap:4px;overflow:auto;overscroll-behavior:contain;pointer-events:auto;scrollbar-width:thin}
    nav button{min-height:40px;border-radius:10px}
    nav button:not(#mark,#add,#all,#clear)::before{display:none}
    nav.selection #make-pdf{order:-1;position:sticky;top:0;z-index:1}
    #make-pdf{background:#eefaf7;color:#103b33;justify-content:center}
    #add:disabled,#make-pdf:disabled{opacity:1;color:#bed2ce;background:#263f3b;cursor:default}
    output{max-width:min(228px,85vw);font-weight:500}
    output:empty{display:none}
    nav button{display:flex;align-items:center;gap:9px;text-align:left}
    nav button::before{content:"";width:16px;height:16px;background:currentColor;mask:var(--icon) center/contain no-repeat}
    #mark{--icon:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 20 20'%3E%3Cpath d='M2 4h16v2H2zM2 9h10v2H2zM2 14h6v2H2z'/%3E%3C/svg%3E")}
    #all{--icon:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 20 20'%3E%3Cpath fill='none' stroke='black' stroke-width='2' stroke-dasharray='4 3' d='M2 2h16v16H2z'/%3E%3Cpath d='M6 6h8v8H6z'/%3E%3C/svg%3E")}
    #clear{--icon:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 20 20'%3E%3Cpath stroke='black' stroke-width='2' d='M4 4l12 12M4 16L16 4'/%3E%3C/svg%3E")}
    #add{--icon:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 20 20'%3E%3Cpath fill='none' stroke='black' stroke-width='2' d='M2 10l5 5L18 4'/%3E%3C/svg%3E");background:#88ddcc;color:#103b33}
    .line{position:absolute;top:0;height:2px;background:var(--ink);pointer-events:auto;touch-action:none;cursor:ns-resize}
    .line::before{content:"";position:absolute;inset:-10px 0;touch-action:none}
    @media(pointer:coarse){.line::before{inset:-14px 0}}
    .line:hover,.line:focus-within{box-shadow:0 1px var(--ink),0 -1px var(--ink)}
    .line button{position:absolute;top:-21px;left:0;padding:0 10px;min-width:44px;border-radius:22px;touch-action:none;cursor:ns-resize;background:var(--ink);border-color:white}
    .line button:active{cursor:ns-resize}
    .cleanup{pointer-events:auto;background:#153e37;color:#f4fffc;border:1px solid #528b7f;border-radius:12px;padding:9px;display:grid;gap:9px;font:500 13px system-ui;max-width:228px}
    /* NOTESNAV_SWITCH_CSS */
    .cleanup label{display:flex;align-items:center;gap:8px;cursor:pointer}
    .line button{min-width:48px;font-variant-numeric:tabular-nums;}
    .line button.x{left:54px;min-width:28px;padding:0 8px;cursor:pointer;font-size:15px;line-height:1.2;background:#5c1f2b}
  `);
  tools.adoptedStyleSheets=[css];
  const dock=document.createElement('aside'),menu=document.createElement('nav'),notice=document.createElement('output');
  tools.append(dock);document.body.append(controller);
  function action(host,id,label,onclick){
    const btn=document.createElement('button');btn.type='button';btn.id=id;btn.textContent=label;btn.onclick=onclick;host.append(btn);return btn;
  }
  let marks=[],whole=false,chatURL=location.href,paintFrame=0,busyAdding=false,addedSignature='';
  const markerNumber=i=>i<2?String(i+1):`${Math.floor(i/2)+1}.${i+1}`;
  // Pin the launcher to the pointer. The menu opens toward available space.
  let position=null,moving=null,skipClick=false;
  function place(){
    const size=44,gap=6;
    const clamp=(v,max)=>Math.max(gap,Math.min(max-gap,v));
    const x=clamp(position?.x??innerWidth-56,innerWidth-size);
    const y=clamp(position?.y??Math.min(80,innerHeight*.15),innerHeight-size);
    dock.style.transform='translate('+x+'px,'+y+'px)';
    // Keep the selection shortcut beside the launcher, including after a drag.
    const left=x>=155;
    Object.assign(floating.host.style,{top:y+'px',left:left?'auto':(x+size+gap)+'px',
      right:left?(innerWidth-x+gap)+'px':'auto'});
    if(menu.hidden)return;
    const above=y-gap*2,below=innerHeight-y-size-gap*2,up=above>below;
    const w=Math.min(220,innerWidth-2*gap);
    menu.style.width=w+'px';
    menu.style.left=(clamp(x+size-w,innerWidth-w)-x)+'px';
    menu.style.top=up?'auto':'50px';menu.style.bottom=up?'50px':'auto';
    menu.style.maxHeight=Math.max(48,up?above:below)+'px';
  }
  const toggle=action(dock,'toggle','',e=>{
    if(skipClick&&e.detail){skipClick=false;return;}
    expand(menu.hidden);
  });
  toggle.setAttribute('aria-label','NotesNav selection tools');
  toggle.title='Click for tools or drag to move';
  toggle.onpointerdown=e=>{
    if(e.button!==0||moving)return;
    skipClick=false;
    const r=toggle.getBoundingClientRect();
    moving={id:e.pointerId,x:e.clientX,y:e.clientY,left:r.left,top:r.top};
    toggle.setPointerCapture(e.pointerId);
  };
  toggle.onpointermove=e=>{
    if(!moving||moving.id!==e.pointerId)return;
    const dx=e.clientX-moving.x,dy=e.clientY-moving.y;
    if(!skipClick&&Math.hypot(dx,dy)<5)return;
    skipClick=true;position={x:moving.left+dx,y:moving.top+dy};place();
  };
  toggle.onpointerup=toggle.onpointercancel=toggle.onlostpointercapture=e=>{
    if(moving?.id===e.pointerId)moving=null;
  };
  window.addEventListener('resize',place);
  dock.append(menu);menu.append(notice);
  // Menu controls should not take the browser's text selection on mouse down.
  menu.addEventListener('mousedown',e=>{
    if(e.button===0&&savedSelection&&!marks.length&&!whole)e.preventDefault();
  });
  function expand(open){
    if(open){rememberSelection();menu.scrollTop=0;
    }
    menu.hidden=!open;
    toggle.setAttribute('aria-expanded',String(open));place();scheduleSelection();
  }
  function turns(){
    const users=cleanup.users?[]:all(userSelector).filter(el=>!closest(parent(el),userSelector));
    // Some desktop layouts hide the page from assistive tech while leaving it visible.
    // Check rendered content rather than rejecting a whole chat by its outer wrapper.
    const excluded='[hidden],[inert],[data-notesnav-ui],nav,aside,form,footer,[contenteditable="true"],[role="navigation"],[role="dialog"],.sr-only';
    const visible=el=>el.isConnected&&!excludedContent(el)&&!(cleanup.users&&el.querySelector(userSelector)&&!el.querySelector(assistantSelector))&&!closest(el,excluded)&&getComputedStyle(el).visibility==='visible'&&
      (el.getBoundingClientRect().height>1||[...el.querySelectorAll('p,pre,li,div,img,svg')].some(n=>n.getBoundingClientRect().height>1));
    const found=[...responses(),...users].filter(visible);
    function addFallback(el){
      if(!visible(el)||found.some(other=>isInside(el,other)||isInside(other,el)))return;
      found.push(el);
    }
    // Keep range detection separate from assistant-only response detection.
    for(const el of all(contentSelector+',.whitespace-pre-wrap')){
      if(closest(el,'main,[role="main"],'+turnSelector)&&!closest(el,'button,pre,code'))addFallback(el);
    }
    for(const el of all(turnSelector+',[role="article"]')){
      if(closest(el,'main,[role="main"],[data-testid^="conversation-turn"],[data-message-id]')&&
        (clean(el.textContent)||el.querySelector(graphicSelector)))addFallback(el);
    }
    if(found.length||/^\/(?:c|share|g)\//.test(location.pathname)){
      const known=new Set(found);
      for(const el of all('main,[role="main"]')){
        const blocks='p,blockquote,figure,h1,h2,h3,h4,h5,h6,ul,ol,table,pre,'+displaySelector+','+graphicSelector;
        for(const block of el.querySelectorAll(blocks)){
          if(known.has(block)||[...ancestors(block,el)].some(n=>known.has(n)))continue;
          if(!closest(block,'header,button,[role="button"],[aria-hidden="true"] svg,[data-notesnav-pdf-user]')&&
            !block.parentElement?.closest(blocks)&&(!block.matches(graphicSelector)||graphicNode(block)))addFallback(block);
        }
      }
    }
    return found.sort((a,b)=>a.compareDocumentPosition(b)&Node.DOCUMENT_POSITION_PRECEDING?1:-1);
  }
  // Keep diagrams, equations, code and tables intact. Prose can be marked by visual line.
  function rowsFor(node){
    const single=[{node}];
    if(!node.matches('p,h1,h2,h3,h4,h5,h6,ul,ol,blockquote')||
      node.querySelector(graphicSelector+',math,.katex,pre,table,code,'+displaySelector))return single;
    const rect=node.getBoundingClientRect();
    if(rect.height<26)return single;
    const walker=document.createTreeWalker(node,NodeFilter.SHOW_TEXT);
    const probe=document.createRange(),rows=[];
    for(let text=walker.nextNode();text;text=walker.nextNode()){
      if(!text.length||closest(text.parentElement,'button,.sr-only,[data-notesnav-ui]'))continue;
      probe.selectNodeContents(text);
      const lines=[...probe.getClientRects()].filter(r=>r.height&&r.width);
      if(!lines.length)continue;
      let start=0;
      for(let i=0;i<lines.length;i++){
        const r=lines[i],mid=(r.top+r.bottom)/2;
        let end=text.length;
        if(i+1<lines.length){
          let lo=start,hi=end;
          while(lo<hi){
            const j=(lo+hi)>>1;
            probe.setStart(text,j);probe.setEnd(text,j+1);
            if(probe.getBoundingClientRect().top>mid)hi=j;else lo=j+1;
          }
          end=lo;
        }
        if(end<=start)continue;
        let row=rows.at(-1);
        if(!row||mid>row.bottom){
          const span=document.createRange();span.setStart(text,start);
          row={node,span,bottom:r.bottom};rows.push(row);
        }
        row.span.setEnd(text,end);start=end;
      }
    }
    return rows.length>1?rows:single;
  }
  function rowRect(item){return (item.span||item.node).getBoundingClientRect();}
  function matchesMark(item,m){
    if(!m||item.node!==m.node)return false;
    if(!item.span||!m.span)return true;
    const text=m.end?m.span.endContainer:m.span.startContainer;
    const pos=m.end?Math.max(0,m.span.endOffset-1):m.span.startOffset;
    return item.span.isPointInRange(text,pos)&&!(item.span.endContainer===text&&item.span.endOffset===pos);
  }
  function anchors(){
    const selector='p,blockquote,figure,h1,h2,h3,h4,h5,h6,ul,ol,table,'+codeSelector+','+displaySelector+','+graphicSelector;
    return turns().flatMap(turn=>{
      const nodes=[],atomic=new Set();
      for(const node of turn.querySelectorAll(selector+',div,section')){
        if(node.matches(ignored)||excludedContent(node)||[...ancestors(node,turn)].some(a=>atomic.has(a)||excludedContent(a)||a.matches(ignored+',nav,aside,form,footer,[contenteditable="true"],.sr-only')))continue;
        if(!node.matches(selector)&&!visualCard(node))continue;
        if(node.getBoundingClientRect().height<=1||getComputedStyle(node).visibility!=='visible')continue;
        atomic.add(node);nodes.push(node);
      }
      const rows=(nodes.length?nodes:[turn]).flatMap(rowsFor);
      return rows.map((row,i)=>({...row,turn,first:i===0,last:i===rows.length-1}));
    });
  }
  function markerRange(a,b){
    const range=document.createRange();
    if(a.first)range.setStartBefore(a.turn);
    else if(a.span)range.setStart(a.span.startContainer,a.span.startOffset);
    else range.setStartBefore(a.node);
    if(b.last)range.setEndAfter(b.turn);
    else if(b.span)range.setEnd(b.span.endContainer,b.span.endOffset);
    else range.setEndAfter(b.node);
    return range;
  }
  // Keep the native selection free for Add selection while showing every pair.
  function highlightMarks(){
    if(takingScreenshot||!globalThis.CSS?.highlights||!globalThis.Highlight)return;
    const name='notesnav-marked';
    CSS.highlights.delete(name);
    const ranges=[];
    for(let i=1;i<marks.length;i+=2){
      let a=marks[i-1],b=marks[i];
      if(!a.node.isConnected||!b.node.isConnected||a.node.getRootNode()!==b.node.getRootNode())continue;
      if(markerRange(a,b).collapsed)[a,b]=[b,a];
      ranges.push(markerRange(a,b));
    }
    if(ranges.length)CSS.highlights.set(name,new Highlight(...ranges));
  }
  // A turn can be remounted while scrolling or opening the side panel.
  // Keep its identity and a character offset independent of visual line wrapping.
  function bookmark(row,end){
    const node=row.node;
    const owner=closest(node,'[data-message-id],[data-turn-id],[data-testid^="conversation-turn-"]');
    const key=owner?.getAttribute('data-message-id')||owner?.getAttribute('data-turn-id')||owner?.getAttribute('data-testid');
    let offset=0;
    if(row.span){
      const prefix=document.createRange();prefix.selectNodeContents(node);
      if(end)prefix.setEnd(row.span.endContainer,row.span.endOffset);
      else prefix.setEnd(row.span.startContainer,row.span.startOffset);
      offset=prefix.toString().length;
    }
    return {key,tag:node.tagName,text:node.textContent,offset};
  }
  function locate(rows,m){
    const direct=rows.findIndex(row=>matchesMark(row,m));
    if(direct>=0)return direct;
    const saved=m.bookmark;
    const candidates=new Set();
    for(const row of rows){
      const node=row.node;
      if(node.tagName!==saved.tag||node.textContent!==saved.text)continue;
      if(node===m.node){candidates.clear();candidates.add(node);break;}
      if(saved.key&&bookmark({node},m.end).key===saved.key)candidates.add(node);
    }
    if(candidates.size!==1)return -1;
    const [node]=candidates;
    const point=m.end?Math.max(0,saved.offset-1):saved.offset;
    return rows.findIndex(row=>{
      if(row.node!==node)return false;
      if(!row.span)return true;
      const start=bookmark(row,false).offset;
      return start<=point&&point<start+row.span.toString().length;
    });
  }
  // Retain rich blocks only in memory, without requesting screenshots or sending
  // anything to the panel. Never save a partial pair or a stale drag position.
  function rememberPair(index){
    const first=index-index%2, start=marks[first],end=marks[first+1];
    if(!start||!end||!start.node.isConnected||!end.node.isConnected||
      start.node.getRootNode()!==end.node.getRootNode())return;
    try{
      let range=markerRange(start,end);
      if(range.collapsed)range=markerRange(end,start);
      if(range.collapsed)return;
      if(cleanup.users)syncUserBoxes();
      const part=selectionResult({range,text:' ',marked:true});
      if(!part.blocks.length||part.jobs.length)return;
      const bytes=JSON.stringify(part.blocks).length;
      const total=marks.reduce((n,m)=>n+(m===end?0:m.saved?.bytes||0),0);
      if(total+bytes<=8_000_000)end.saved={part,bytes};
    }catch{
      // Live capture reports size limits and unsupported graphics on submit.
    }
  }
  function readMarked(){
    if(chatURL!==location.href)throw Error('The chat changed. Set your markers again.');
    const result={blocks:[],jobs:[],warnings:[]};
    function include(part){
      for(const key of Object.keys(result))result[key].push(...part[key]);
    }
    // The range spans both edges. Replies-only filtering runs before conversion.
    if(cleanup.users)syncUserBoxes();
    const rows=anchors();
    if(whole&&!rows.length)throw Error('No chat content found. Refresh the chat and try again.');
    const intervals=[],restored=[];
    if(whole)intervals.push([0,rows.length-1]);
    else for(let i=0;i<marks.length;i+=2){
      const start=locate(rows,marks[i]),end=locate(rows,marks[i+1]);
      if(start<0||end<0){
        const saved=marks[i+1].saved;
        if(!saved)throw Error('Scroll back to marker '+markerNumber(start<0?i:i+1)+' to reload it, then retry. Your other markers are kept.');
        restored.push({before:intervals.length,part:saved.part});
        continue;
      }
      intervals.push([Math.min(start,end),Math.max(start,end)]);
    }
    const merged=[];
    for(const pair of intervals.sort((a,b)=>a[0]-b[0])){
      const last=merged.at(-1);
      if(last&&pair[0]<=last[1])last[1]=Math.max(last[1],pair[1]);
      else merged.push(pair);
    }
    function captureSpan(a,b){
      const range=markerRange(a,b);
      if(range.collapsed)throw Error('The chat changed. Check the marked lines and try again.');
      const part=selectionResult({range,text:range.toString()||' ',marked:true});
      if(!part.blocks.length)throw Error('This selection is unavailable. Scroll through the marked messages and try again.');
      include(part);
    }
    let completed=0;
    for(const [start,end] of merged){
      while(restored.length&&restored[0].before<=completed)include(restored.shift().part);
      completed+=intervals.filter(([a,b])=>a>=start&&b<=end).length;
      // A browser range cannot cross a shadow root.
      let first=start;
      for(let i=start;i<=end;i++){
        if(i!==end&&rows[i].node.getRootNode()===rows[i+1].node.getRootNode())continue;
        captureSpan(rows[first],rows[i]);first=i+1;
      }
    }
    for(const saved of restored)include(saved.part);
    return result;
  }
  function chatColumn(node){
    const main=closest(node,'main,[role="main"]');
    // The centered thread wrapper stays the same width even for a short user bubble.
    const thread=closest(node,'[class*="thread-content-max-width"],[class*="thread-content-width"],[data-testid="conversation-turn-content"]');
    const turn=closest(node,'[data-message-author-role],article,[data-testid^="conversation-turn"],[data-turn-id],[data-message-id],[data-turn],[role="article"]');
    const prose=closest(node,contentSelector);
    const column=thread||(!isUser(node)&&prose)||turn||main||node;
    const area=main?.getBoundingClientRect();
    const rect=column.getBoundingClientRect();
    const left=Math.max(0,area?.left||0,rect.width?rect.left:0);
    const right=Math.min(innerWidth,area?.right||innerWidth,rect.width?rect.right:innerWidth);
    return {left,right,top:Math.max(0,area?.top||0),bottom:Math.min(innerHeight,area?.bottom||innerHeight)};
  }
  function drawLines(){
    paintFrame=0;
    if(chatURL!==location.href){resetMarks();expand(false);return;}
    for(const m of marks){
      const r=rowRect(m),y=m.end?r.bottom:r.top;
      const {left,right,top,bottom}=chatColumn(m.node);
      const width=right-left;
      m.line.hidden=!m.node.isConnected||!r.height||y<top||y>bottom||width<48;
      if(m.line.hidden)continue;
      m.line.style.width=width+'px';
      m.line.style.transform='translate('+left+'px,'+y+'px)';
    }
  }
  function scheduleLines(){
    if((marks.length||whole)&&!paintFrame)paintFrame=requestAnimationFrame(drawLines);
  }
  document.addEventListener('scroll',scheduleLines,{capture:true,passive:true});
  window.addEventListener('resize',scheduleLines);
  const resizeMarks=new ResizeObserver(scheduleLines);
  function relabel(){
    marks.forEach((m,i)=>{
      const role=m.end?'End ':'Start ';
      m.handle.id='marker-'+(i+1);m.handle.textContent=markerNumber(i);
      m.handle.setAttribute('aria-label',role+markerNumber(i)+'. Drag the line vertically or use arrow keys');
      m.cross.setAttribute('aria-label','Remove '+role+markerNumber(i));
    });
  }
  function syncTools(){
    relabel();
    controller.style.display=cleanup.showOverlay?'':'none';
    if(!cleanup.showOverlay&&!menu.hidden)expand(false);
    optionsBtn.textContent=cleanup.users?'Clean chat · Replies only':'Clean chat · Prompts on';
    highlightMarks();
    const n=marks.length;
    markBtn.textContent=(n%2?'End ':'Start ')+markerNumber(n);
    markBtn.hidden=whole;
    addBtn.hidden=pdfBtn.hidden=!whole&&!n;
    addBtn.disabled=pdfBtn.disabled=busyAdding||(!whole&&(!n||n%2===1));
    addBtn.textContent=whole?'Add whole chat':'Add all marked'+(n>=2?' ('+Math.floor(n/2)+')':'');
    menu.scrollTop=0;
    clearBtn.hidden=!n&&!whole;allBtn.hidden=whole||!!n;
    notice.textContent=whole?(cleanup.users?'All loaded assistant replies.':'All loaded messages, including yours.'):n%2?'Drag the line up or down, then tap End '+markerNumber(n)+'.':n?'Drag either line up or down to adjust the selection.':'';
    undoBtn.hidden=!n;
    scheduleLines();
  }
  function resetMarks(){
    for(const m of marks)m.line.remove();
    resizeMarks.disconnect();marks=[];whole=false;addedSignature='';chatURL=location.href;syncTools();
  }
  function nearest(list,y,end){
    let node=null,distance=Infinity;
    for(const item of list){
      const r=rowRect(item),edge=end?r.bottom:r.top;
      if(r.bottom<0||r.top>innerHeight||!r.height)continue;
      if(Math.abs(edge-y)<distance){distance=Math.abs(edge-y);node=item;}
    }
    return node;
  }
  function dropMarker(m){
    const i=marks.indexOf(m);
    if(i<0||busyAdding)return;
    const first=i-i%2;
    let removed;
    if(!m.end){
      // Removing a start also removes its end.
      removed=marks.splice(first,marks[first+1]?2:1);
    }else{
      // Removing an end keeps its start, so the end can be chosen again.
      removed=marks.splice(i,1);
      if(i<marks.length){
        // A later pair follows: park this start as the open marker, or drop it if one is already open.
        const [start]=marks.splice(first,1);
        if(marks.length%2===0)marks.push(start);else removed.push(start);
      }
    }
    for(const r of removed){
      r.line.remove();
      if(!marks.some(other=>other.node===r.node))resizeMarks.unobserve(r.node);
    }
    syncTools();updateFloating();
  }
  // The panel uses this key to skip a marked range it already holds.
  function sourceKeyOf(signature){
    if(!signature)return '';
    let h=5381;
    for(let i=0;i<signature.length;i++)h=((h<<5)+h+signature.charCodeAt(i))>>>0;
    return 'marks:'+h.toString(36)+':'+signature.length;
  }
  function markSignature(){
    const flags=['users','labels','actions','removeActivity'].map(k=>cleanup[k]?1:0).join('');
    if(whole)return 'whole'+flags;
    if(!marks.length||marks.length%2)return '';
    return flags+marks.map(m=>[m.bookmark.key,m.bookmark.offset,m.bookmark.text.length,m.bookmark.text.slice(0,40)].join('|')).join('~');
  }
  function addMarker(){
    if(busyAdding)return;
    if(chatURL!==location.href)resetMarks();
    clearSelection(true);
    const end=marks.length%2===1,index=marks.length,list=anchors();
    const anchor=nearest(list,innerHeight*(end ? .72 : .28),end);
    if(!anchor){notice.textContent=list.length?'Scroll until a message is visible, then try again.':'No chat detected. Refresh the chat or highlight text and use Add selection.';return;}
    const {node,span}=anchor;
    const edge=rowRect(anchor)[end?'bottom':'top'];
    if(edge<24||edge>innerHeight-24)node.scrollIntoView({block:end?'end':'start',behavior:'instant'});
    const line=document.createElement('div');line.className='line';
    line.style.setProperty('--ink',end?'#4c49ad':'#087264');tools.append(line);
    const handle=action(line,'marker-'+(index+1),markerNumber(index),null);
    const cross=document.createElement('button');cross.type='button';cross.className='x';cross.textContent='\u00d7';
    cross.onpointerdown=e=>e.stopPropagation();
    cross.onclick=e=>{e.stopPropagation();dropMarker(m);};
    line.append(cross);
    const m={...anchor,line,end,bookmark:bookmark(anchor,end),handle,cross};marks.push(m);resizeMarks.observe(node);resizeMarks.observe(document.body);
    if(end)rememberPair(index);
    const at=()=>marks.indexOf(m);
    function setNode(next){
      if(!next||matchesMark(next,m))return;
      const old=m.node;
      const finish=marks[at()-at()%2+1];
      if(finish)delete finish.saved;
      Object.assign(m,next,{span:next.span,bookmark:bookmark(next,end)});
      highlightMarks();
      if(!marks.some(other=>other.node===old))resizeMarks.unobserve(old);
      resizeMarks.observe(m.node);scheduleLines();
    }
    let drag=null,frame=0,dragged=false;
    function scrollHost(el){
      for(let p=parent(el);p&&p!==document.body;p=parent(p)){
        if(/auto|scroll/.test(getComputedStyle(p).overflowY)&&p.scrollHeight>p.clientHeight+2)return p;
      }
      return document.scrollingElement;
    }
    function updateDrag(){
      frame=0;if(!drag||!marks.includes(m)){drag=null;return;}
      const host=scrollHost(m.node),bounds=host===document.scrollingElement?{top:0,bottom:innerHeight}:host.getBoundingClientRect();
      const top=Math.max(0,bounds.top),bottom=Math.min(innerHeight,bounds.bottom),edge=64;
      const speed=drag.y<top+edge?-Math.min(24,(top+edge-drag.y)/3):
        drag.y>bottom-edge?Math.min(24,(drag.y-bottom+edge)/3):0;
      if(speed)host.scrollTop+=speed;
      if(performance.now()-drag.at>350){drag.targets=anchors();drag.at=performance.now();}
      setNode(nearest(drag.targets,Math.max(top,Math.min(bottom,drag.y)),end));
      scheduleLines();
      if(speed&&!frame)frame=requestAnimationFrame(updateDrag);
    }
    function queueDrag(){if(!frame)frame=requestAnimationFrame(updateDrag);}
    line.onpointerdown=e=>{
      if(busyAdding||drag||e.button!==0)return;
      e.preventDefault();dragged=false;
      drag={id:e.pointerId,y:e.clientY,startY:e.clientY,offset:e.clientY-line.getBoundingClientRect().top,
        targets:anchors(),at:performance.now()};
      line.setPointerCapture(e.pointerId);
    };
    line.onpointermove=e=>{
      if(!drag||!line.hasPointerCapture(e.pointerId))return;
      drag.y=e.clientY-drag.offset;
      if(Math.abs(e.clientY-drag.startY)>4)dragged=true;
      if(dragged){if(!menu.hidden)expand(false);queueDrag();}
    };
    function finishDrag(e){
      if(!drag||drag.id!==e.pointerId)return;
      if(drag&&dragged&&e.type==='pointerup'){
        cancelAnimationFrame(frame);drag.y=e.clientY-drag.offset;updateDrag();
      }
      if(drag&&dragged&&e.type==='pointerup')expand(true);
      if(dragged)rememberPair(at());
      drag=null;cancelAnimationFrame(frame);frame=0;
    }
    line.onpointerup=line.onpointercancel=line.onlostpointercapture=finishDrag;
    line.onclick=()=>{if(!dragged)expand(true);dragged=false;};
    handle.onkeydown=e=>{
      if(!['ArrowUp','ArrowDown'].includes(e.key)||busyAdding)return;
      e.preventDefault();const rows=anchors(),pos=locate(rows,m);
      if(pos<0)return;
      setNode(rows[pos+(e.key==='ArrowUp'?-1:1)]);
      rememberPair(at());
      m.node.scrollIntoView({block:'nearest'});
    };
    syncTools();
    // Place the handle before the next pointer event, even on slow frames.
    cancelAnimationFrame(paintFrame);drawLines();
  }
  const markBtn=action(menu,'mark','Start 1',addMarker);
  const addBtn=action(menu,'add','Add all marked',()=>submitCapture(addBtn));
  const pdfBtn=action(menu,'make-pdf','Add & generate PDF',()=>submitCapture(pdfBtn));
  async function submitCapture(button){
    const selection=button===floating.button||(!whole&&!marks.length);
    if(busyAdding||(!selection&&marks.length%2)||button.disabled)return;
    if(button===addBtn&&!selection&&markSignature()===addedSignature){
      notice.textContent='These markers are already added. Move a marker or add new ones.';menu.scrollTop=0;return;
    }
    const producer=selection?()=>selectionResult(selectedRange()):readMarked;
    const controls=[markBtn,clearBtn,undoBtn,optionsBtn,allBtn,addBtn,pdfBtn,floating.button,
      ...options.querySelectorAll('input')].filter(el=>el!==button);
    busyAdding=true;
    controls.forEach(el=>el.disabled=true);
    const ok=await collect(button,producer,button.textContent,selection?'':sourceKeyOf(markSignature()));
    busyAdding=false;
    controls.forEach(el=>el.disabled=false);
    if(ok){
      if(button===pdfBtn){
        // A generated PDF finishes the job: clear markers and selection whatever the keep settings say.
        resetMarks();clearSelection(true);
      }else{
        if(!selection)addedSignature=markSignature();
        if(selection&&!cleanup.keepSelection)clearSelection(true);
        if(!cleanup.keepMarkers)resetMarks();
      }
      expand(false);
    }else{
      notice.textContent=button.title;menu.scrollTop=0;
      if(menu.hidden)expand(true);
    }
  }
  const allBtn=action(menu,'all','Select all',()=>{resetMarks();clearSelection(true);whole=true;syncTools();});
  const undoBtn=action(menu,'undo-marker','Undo last marker',()=>{
    const m=marks.pop();if(m){m.line.remove();if(!marks.some(other=>other.node===m.node))resizeMarks.unobserve(m.node);}
    syncTools();
  });
  const clearBtn=action(menu,'clear','Clear markers',resetMarks);
  const options=document.createElement('section');options.className='cleanup';options.hidden=true;
  const optionsBtn=action(menu,'cleanup','Clean chat',()=>{
    options.hidden=!options.hidden;optionsBtn.setAttribute('aria-expanded',String(!options.hidden));
  });
  const cleanupInputs=new Map();
  function changeCleanup(key,value){
    if(!Object.hasOwn(cleanup,key)||typeof value!=='boolean')return;
    // Save the highlight before a filter hides it and the browser clears it.
    rememberSelection();
    cleanup[key]=value;
    const input=cleanupInputs.get(key);
    if(input)input.checked=value;
    saveCleanup();
    // Only the chat filters change what a marked range captures. Keep, overlay and
    // similar switches leave the page and the saved marker content alone.
    if(!['keepSelection','keepMarkers','showOverlay'].includes(key)){
      applyCleanup();
      markProgress();
      for(let i=1;i<marks.length;i+=2){
        delete marks[i].saved;
        rememberPair(i);
      }
    }
    const scroll=menu.scrollTop;
    syncTools();updateFloating();
    menu.scrollTop=scroll;
  }
  for(const [key,id,label] of [
    ['hideInChat','hide-in-chat','Also hide from the chat page'],
    ['labels','labels','Hide chat labels & thinking status'],
    ['actions','actions','Hide feedback, copy & share icons'],
    ['users','users','Hide my messages & boxes'],
    ['removeActivity','activity','Remove useless content']
  ]){
    const row=document.createElement('label'),input=document.createElement('input');
    input.type='checkbox';input.className='notesnav-switch';input.role='switch';
    input.id='clean-'+id;input.checked=cleanup[key];
    cleanupInputs.set(key,input);
    input.onchange=()=>changeCleanup(key,input.checked);
    row.append(input,document.createTextNode(label));options.append(row);
  }
  menu.append(options);applyCleanup();
  syncTools();expand(false);

  function scan(){
    return responses().map((el,i)=>({index:i,id:el.getAttribute('data-message-id')||'',preview:preview(content(el))}));
  }
  // Android adapter: no privileged JavaScript bridge on the remote page.
  let shotId=0, shotPending=null;
  globalThis.__notesnavAndroid = {
    state:null, shot:null,
    settings(values) {
      for(const key of ['hideInChat','labels','actions','users','removeActivity'])
        if(typeof values[key]==='boolean')changeCleanup(key,values[key]);
      changeCleanup('showOverlay',false);
      return true;
    },
    start() {
      if(this.state?.status==='running')return false;
      this.state={status:'running'};
      fullScanAt=-Infinity;rootCache=null;
      whole=true;chatURL=location.href;
      captureOnce(readMarked).then(result=>{
        this.state={status:'done',result:filterUselessBlocks(result)};
      },error=>{this.state={status:'error',error:String(error.message||error)};});
      return true;
    },
    screenshot() {
      return new Promise((resolve,reject)=>{
        const id=++shotId;
        const timer=setTimeout(()=>{shotPending=null;this.shot=null;reject(Error('Screenshot timed out.'));},10000);
        shotPending={id,resolve:value=>{clearTimeout(timer);resolve(value);}};
        this.shot=id;
      });
    },
    deliver(id,value) {
      if(shotPending?.id!==id)return;
      const pending=shotPending;shotPending=null;this.shot=null;pending.resolve(value);
    }
  };
})();
