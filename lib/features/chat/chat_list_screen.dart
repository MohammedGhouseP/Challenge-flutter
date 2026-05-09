import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_text_styles.dart';

/// Placeholder — replaced in Part 5.
class ChatListScreen extends StatelessWidget {
  const ChatListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.chat_bubble_outline_rounded,
              size: 64, color: AppColors.primary),
          const SizedBox(height: 16),
          Text('Chats', style: AppTextStyles.headingMedium),
          const SizedBox(height: 8),
          Text('Coming in Part 5', style: AppTextStyles.bodySmall),
        ],
      ),
    );
  }
}
