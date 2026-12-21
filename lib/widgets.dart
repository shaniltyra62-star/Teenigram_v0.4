import 'package:flutter/material.dart';

Color surfaceOf(BuildContext c) => Theme.of(c).brightness == Brightness.dark
    ? const Color(0xFF1C1C1E)
    : Colors.white;

class Avatar extends StatelessWidget {
  final String name;
  final String? url;
  final String kind;
  final double radius;
  final bool online;
  final Color? ring;
  const Avatar({
    super.key,
    required this.name,
    this.url,
    this.kind = 'direct',
    this.radius = 24,
    this.online = false,
    this.ring,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget core;
    if (url != null && url!.isNotEmpty) {
      core = CircleAvatar(radius: radius, backgroundImage: NetworkImage(url!));
    } else if (kind == 'saved') {
      core = CircleAvatar(
        radius: radius,
        backgroundColor: cs.primary,
        child: Icon(Icons.bookmark, color: cs.onPrimary, size: radius),
      );
    } else if (kind == 'group') {
      core = CircleAvatar(
        radius: radius,
        child: Icon(Icons.group, size: radius),
      );
    } else if (kind == 'channel') {
      core = CircleAvatar(
        radius: radius,
        child: Icon(Icons.campaign, size: radius),
      );
    } else {
      core = CircleAvatar(
        radius: radius,
        child: Text(
          name.isEmpty ? '?' : name[0].toUpperCase(),
          style: TextStyle(fontSize: radius * 0.8),
        ),
      );
    }
    if (ring != null) {
      core = Container(
        padding: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: ring!, width: 2.5),
        ),
        child: core,
      );
    }
    if (!online) return core;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        core,
        Positioned(
          right: 0,
          bottom: 0,
          child: Container(
            width: radius * 0.5,
            height: radius * 0.5,
            decoration: BoxDecoration(
              color: const Color(0xFF34C759),
              shape: BoxShape.circle,
              border: Border.all(color: surfaceOf(context), width: 2),
            ),
          ),
        ),
      ],
    );
  }
}

class BrandLogo extends StatelessWidget {
  final double size;
  const BrandLogo({super.key, this.size = 110});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [Color(0xFF8E7CFF), Color(0xFF5A4BDA)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(
            Icons.chat_bubble_rounded,
            color: Colors.white,
            size: size * 0.55,
          ),
          Padding(
            padding: EdgeInsets.only(bottom: size * 0.04),
            child: Text(
              'T',
              style: TextStyle(
                color: const Color(0xFF5A4BDA),
                fontSize: size * 0.24,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Rounded floating button/container used in headers.
class Pill extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  const Pill({super.key, required this.child, this.onTap});
  @override
  Widget build(BuildContext context) {
    return Material(
      color: surfaceOf(context),
      elevation: 2,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: child,
        ),
      ),
    );
  }
}

class Section extends StatelessWidget {
  final List<Widget> children;
  const Section({super.key, required this.children});
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      decoration: BoxDecoration(
        color: surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}
