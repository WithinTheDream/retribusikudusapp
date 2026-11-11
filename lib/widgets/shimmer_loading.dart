import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

class ShimmerBox extends StatelessWidget {
  final double width;
  final double height;
  final double borderRadius;

  const ShimmerBox({
    super.key,
    required this.width,
    required this.height,
    this.borderRadius = 8,
  });

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: const Color(0xFFE2E8F0),
      highlightColor: const Color(0xFFF8FAFC),
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(borderRadius),
        ),
      ),
    );
  }
}

class BerandaSkeleton extends StatelessWidget {
  const BerandaSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 18.0, vertical: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Header Skeleton
          Row(
            children: [
              const ShimmerBox(width: 48, height: 48, borderRadius: 24),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ShimmerBox(width: 80, height: 12, borderRadius: 4),
                    SizedBox(height: 6),
                    ShimmerBox(width: 140, height: 18, borderRadius: 4),
                  ],
                ),
              ),
              const ShimmerBox(width: 40, height: 40, borderRadius: 20),
            ],
          ),
          const SizedBox(height: 20),

          // Banner Slider Skeleton
          const ShimmerBox(width: double.infinity, height: 140, borderRadius: 16),
          const SizedBox(height: 8),
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(
                3,
                (i) => const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 3),
                  child: ShimmerBox(width: 8, height: 8, borderRadius: 4),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Waste Cycle Status Skeleton
          const ShimmerBox(width: double.infinity, height: 110, borderRadius: 16),
          const SizedBox(height: 24),

          // Menu Cepat Title
          const ShimmerBox(width: 100, height: 16, borderRadius: 4),
          const SizedBox(height: 12),

          // Quick Access Grid Skeleton (4 cards)
          Row(
            children: [
              Expanded(child: const ShimmerBox(width: double.infinity, height: 85, borderRadius: 14)),
              const SizedBox(width: 12),
              Expanded(child: const ShimmerBox(width: double.infinity, height: 85, borderRadius: 14)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: const ShimmerBox(width: double.infinity, height: 85, borderRadius: 14)),
              const SizedBox(width: 12),
              Expanded(child: const ShimmerBox(width: double.infinity, height: 85, borderRadius: 14)),
            ],
          ),
          const SizedBox(height: 24),

          // Tagihan Summary Card Skeleton
          const ShimmerBox(width: double.infinity, height: 130, borderRadius: 18),
        ],
      ),
    );
  }
}

class TagihanListSkeleton extends StatelessWidget {
  const TagihanListSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          const ShimmerBox(width: double.infinity, height: 140, borderRadius: 18),
          const SizedBox(height: 18),
          const ShimmerBox(width: double.infinity, height: 44, borderRadius: 12),
          const SizedBox(height: 18),
          ...List.generate(
            3,
            (index) => const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: ShimmerBox(width: double.infinity, height: 80, borderRadius: 14),
            ),
          ),
        ],
      ),
    );
  }
}
