import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import '../widgets/empty_state.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';
import '../widgets/skeleton.dart';

class MyNotesScreen extends StatelessWidget {
  const MyNotesScreen({
    super.key,
    required this.userEmail,
    required this.posts,
    required this.loading,
    required this.onDeletePost,
    required this.onOpenLogin,
  });

  final String? userEmail;
  final List<UserPostSummary> posts;
  final bool loading;
  final Future<void> Function(UserPostSummary post) onDeletePost;
  final VoidCallback onOpenLogin;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My Notes & Posts')),
      body: SliverPageBody(
        title: 'My Notes',
        slivers: [
          if (userEmail == null)
            SliverToBoxAdapter(child: SectionCard(
              icon: Icons.login,
              title: 'Sign in required',
              children: [
                const Text('Sign in to view your NotesNav posts.'),
                FilledButton.icon(
                  onPressed: onOpenLogin,
                  icon: const Icon(Icons.login),
                  label: const Text('Sign In'),
                ),
              ],
            ))
          else if (loading || posts.isEmpty)
            SliverToBoxAdapter(child: SectionCard(
              icon: Icons.article_outlined,
              title: 'Your Posts (${posts.length})',
              children: [
                if (loading)
                  const SkeletonSectionList()
                else if (posts.isEmpty)
                  const EmptyState(
                    Icons.article_outlined,
                    'You have not created any NotesNav posts yet.',
                  )
              ],
            ))
          else
            SliverSectionRows(
              header: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: Row(spacing: 8, children: [
                  Icon(Icons.article_outlined, color: Theme.of(context).colorScheme.primary),
                  Expanded(child: Text('Your Posts (${posts.length})',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
                ]),
              ),
              itemCount: posts.length,
              itemBuilder: (_, index) {
                final post = posts[index];
                return ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(post.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text([
                    if (post.category.isNotEmpty) post.category,
                    '${post.views} views', '${post.likes} likes',
                  ].join(' • ')),
                  trailing: IconButton(icon: const Icon(Icons.delete_outline),
                    tooltip: 'Delete post', onPressed: () => onDeletePost(post)),
                );
              },
            ),
        ],
      ),
    );
  }
}
