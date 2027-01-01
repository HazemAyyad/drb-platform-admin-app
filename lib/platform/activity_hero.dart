import 'package:flutter/material.dart';

class ActivityHero extends StatelessWidget {
  const ActivityHero(
      {super.key,
      required this.restaurant,
      required this.title,
      required this.action,
      required this.onAction});
  final bool restaurant;
  final String title, action;
  final VoidCallback onAction;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
              colors: restaurant
                  ? const [Color(0xffa33719), Color(0xffce642d)]
                  : const [Color(0xff095639), Color(0xff159543)])),
      child: Row(children: [
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: const TextStyle(
                  fontSize: 23,
                  height: 1.4,
                  color: Colors.white,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          FilledButton.icon(
              onPressed: onAction,
              style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xfffff7e9),
                  foregroundColor: restaurant
                      ? const Color(0xff813213)
                      : const Color(0xff075334),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10))),
              icon: Icon(restaurant ? Icons.add : Icons.point_of_sale_outlined,
                  size: 19),
              label: Text(action,
                  style: const TextStyle(fontWeight: FontWeight.bold))),
        ])),
        const SizedBox(width: 8),
        Image.asset(
            restaurant
                ? 'assets/images/activity_toast.png'
                : 'assets/images/activity_groceries.png',
            width: MediaQuery.sizeOf(context).width < 400 ? 115 : 165,
            height: 115,
            fit: BoxFit.contain),
      ]));
}
