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
            const SliverToBoxAdapter(child: SectionCard(
              icon: Icons.login, title: 'Sign in required',
              children: [
                Text('Sign in to view your NotesNav posts.'),
                FilledButton.icon(onPressed: onOpenLogin, icon: const Icon(Icons.login), label: const Text('Sign In')),
              ],
            ))
          else if (loading)
            const SliverToBoxAdapter(child: SkeletonSectionList())
          else if (posts.isEmpty)
            const SliverToBoxAdapter(child: SectionCard(
              icon: Icons.article_outlined, title: 'Your Posts (0)',
              children: [EmptyState(Icons.article_outlined,
                'You have not created any NotesNav posts yet.')],
            ))
          else ...[
            SliverToBoxAdapter(child: SectionCard(
              icon: Icons.article_outlined, title: 'Your Posts (${posts.length})',
            )),
            SliverList(delegate: SliverChildBuilderDelegate(
              (context, index) {
                final post = posts[index];
                return ListTile(
                  key: ValueKey(post.id),
                  leading: const Icon(Icons.description_outlined),
                  title: Text(post.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text([
                    if (post.category.isNotEmpty) post.category,
                    '${post.views} views', '${post.likes} likes',
                  ].join(' • ')),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline), tooltip: 'Delete post',
                    onPressed: () => onDeletePost(post),
                  ),
                );
              },
              childCount: posts.length,
              addAutomaticKeepAlives: false,
              addRepaintBoundaries: true,
            )),
          ],
        ],
      ),
    );
  }
}
