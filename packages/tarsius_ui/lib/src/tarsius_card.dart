import 'package:flutter/material.dart';

class TarsiusCard extends StatelessWidget {
  const TarsiusCard({
    super.key,
    this.title,
    this.trailing,
    required this.child,
    this.expand = true,
  });

  final String? title;
  final Widget? trailing;
  final Widget child;

  /// When true the child fills the card (card must have bounded height).
  final bool expand;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    if (trailing != null) trailing!,
                  ],
                ),
              ),
            if (expand) Expanded(child: child) else child,
          ],
        ),
      ),
    );
  }
}
