import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import '../widgets/empty_state.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';

class MyNotesScreen extends StatelessWidget {
  const MyNotesScreen({
    super.key,
    required this.userEmail,
    required this.posts,
    required this.loading,
    required this.onRefresh,
    required this.onDeletePost,
    required this.onOpenLogin,
  });

  final String? userEmail;
  final List<UserPostSummary> posts;
  final bool loading;
  final Future<void> Function() onRefresh;
  final Future<void> Function(UserPostSummary post) onDeletePost;
  final VoidCallback onOpenLogin;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My Notes & Posts')),
      body: PageBody(
        title: 'My Notes',
        subtitle: 'Manage your contributed NotesNav posts.',
        children: [
          if (userEmail == null)
            SectionCard(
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
            )
          else
            SectionCard(
              icon: Icons.article_outlined,
              title: 'Your Posts (${posts.length})',
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    onPressed: loading ? null : () => onRefresh(),
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Refresh'),
                  ),
                ),
                if (loading)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: CircularProgressIndicator(),
                    ),
                  )
                else if (posts.isEmpty)
                  const EmptyState(
                    Icons.article_outlined,
                    'You have not created any NotesNav posts yet.',
                  )
                else
                  Column(
                    children: posts
                        .map(
                          (post) => ListTile(
                            leading: const Icon(Icons.description_outlined),
                            title: Text(
                              post.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              [
                                if (post.category.isNotEmpty) post.category,
                                '${post.views} views',
                                '${post.likes} likes',
                              ].join(' • '),
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline),
                              tooltip: 'Delete post',
                              onPressed: () => onDeletePost(post),
                            ),
                          ),
                        )
                        .toList(),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
