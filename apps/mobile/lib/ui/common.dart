import 'dart:io';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../core/logic.dart';
import '../core/models.dart';

const teal = Color(0xFF0D5C63), orange = Color(0xFFF4A259), ink = Color(0xFF14302F), paper = Color(0xFFF7F8F4);
const muted = Color(0xFF4A625F), line = Color(0xFFE6EBE5), danger = Color(0xFFA3271B), good = Color(0xFF2F7D4A), softOrange = Color(0xFFFDEBD8);

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);
  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// For button handlers, which must not listen.
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

ThemeData appTheme([Color primary = teal]) {
  final scheme = ColorScheme.fromSeed(seedColor: primary, primary: primary, surface: paper, onSurface: ink, error: danger);
  // Theme text styles replace the defaults, so they must name the system font themselves.
  final font = ThemeData().textTheme.bodyMedium!.fontFamily;
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: paper,
    splashFactory: NoSplash.splashFactory,
    appBarTheme: AppBarTheme(
        backgroundColor: paper, surfaceTintColor: Colors.transparent, centerTitle: true, elevation: 0,
        titleTextStyle: TextStyle(fontFamily: font, fontSize: 17, fontWeight: FontWeight.w600, color: ink)),
    cardTheme: CardThemeData(color: Colors.white, elevation: 0, margin: EdgeInsets.zero, clipBehavior: Clip.antiAlias, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), textStyle: TextStyle(fontFamily: font, fontSize: 16, fontWeight: FontWeight.w600))),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: primary, textStyle: TextStyle(fontFamily: font, fontSize: 16, fontWeight: FontWeight.w600))),
    inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: Colors.white, contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14), hintStyle: const TextStyle(color: Color(0xFF6E817E)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFC6D3CD))),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: primary, width: 2)),
        disabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: line))),
    switchTheme: SwitchThemeData(trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? primary : null)),
    dividerTheme: const DividerThemeData(color: line, space: 1, thickness: 1),
    listTileTheme: ListTileThemeData(contentPadding: const EdgeInsets.symmetric(horizontal: 14), subtitleTextStyle: TextStyle(fontFamily: font, fontSize: 14, color: muted, height: 1.35), titleTextStyle: TextStyle(fontFamily: font, fontSize: 16, color: ink)),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: paper, surfaceTintColor: Colors.transparent, showDragHandle: true),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: ink),
  );
}

/// Buttons and switches take the color of the collection they belong to.
class CollectionTheme extends StatelessWidget {
  const CollectionTheme(this.collection, {super.key, required this.child});
  final Collection collection;
  final Widget child;
  @override
  Widget build(BuildContext context) => Theme(data: appTheme(Color(collection.color)), child: child);
}

IconData collectionIcon(String name) => switch (name) {
      'mushroom' => Icons.forest,
      'sight' => Icons.photo_camera_back,
      'cup' => Icons.local_cafe,
      'fish' => Icons.set_meal,
      'camera' => Icons.camera_alt,
      _ => Icons.star,
    };

class CollectionTile extends StatelessWidget {
  const CollectionTile(this.collection, {super.key, this.size = 36});
  final Collection collection;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
      width: size, height: size,
      decoration: BoxDecoration(color: Color(collection.color), borderRadius: BorderRadius.circular(size * .3)),
      child: Icon(collectionIcon(collection.icon), color: Colors.white, size: size * .58));
}

/// Names the collection a screen belongs to.
class OwnerLine extends StatelessWidget {
  const OwnerLine(this.collection, {super.key});
  final Collection collection;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(children: [CollectionTile(collection, size: 22), const SizedBox(width: 7), Flexible(child: Text(collection.name, style: const TextStyle(fontSize: 14, color: muted, fontWeight: FontWeight.w600)))]));
}

class Heading extends StatelessWidget {
  const Heading(this.text, {super.key, this.action, this.onAction});
  final String text;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 4),
      child: Row(children: [
        Expanded(child: Semantics(header: true, child: Text(text, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: muted)))),
        if (action != null) TextButton(onPressed: onAction, child: Text(action!)) else const SizedBox(height: 32),
      ]));
}

class Note extends StatelessWidget {
  const Note(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Text(text, style: const TextStyle(fontSize: 14, color: muted, height: 1.4));
}

/// White rounded block with thin lines between its rows.
class Rows extends StatelessWidget {
  const Rows(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Card(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, w) in children.indexed) ...[if (i > 0) const Divider(), w]
      ]));
}

/// A problem with one way to fix it.
class Banner2 extends StatelessWidget {
  const Banner2(this.title, this.text, {super.key, this.action, this.onAction});
  final String title, text;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Container(
      margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      decoration: BoxDecoration(color: softOrange, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text(text, style: const TextStyle(fontSize: 14, height: 1.35)),
        if (action != null) TextButton(style: TextButton.styleFrom(padding: EdgeInsets.zero), onPressed: onAction, child: Text(action!)) else const SizedBox(height: 6),
      ]));
}

class SoftButton extends StatelessWidget {
  const SoftButton(this.text, {super.key, this.onPressed, this.icon, this.color});
  final String text;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color? color;
  @override
  Widget build(BuildContext context) => FilledButton(
      style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDFECEB), foregroundColor: color ?? Theme.of(context).colorScheme.primary),
      onPressed: onPressed,
      child: Row(mainAxisSize: MainAxisSize.min, children: [if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)], Flexible(child: Text(text, textAlign: TextAlign.center))]));
}

/// Choose one of a few.
class Segments<T> extends StatelessWidget {
  const Segments({super.key, required this.options, required this.value, required this.onChanged, this.colors = const {}});
  final Map<T, String> options;
  final T? value;
  final ValueChanged<T> onChanged;
  final Map<T, Color> colors;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: const Color(0xFFE2EAE3), borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        for (final e in options.entries)
          Expanded(
              child: Semantics(
                  button: true, selected: e.key == value,
                  child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(e.key),
                      child: Container(
                          constraints: const BoxConstraints(minHeight: 42), alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                          decoration: e.key == value ? BoxDecoration(color: colors[e.key] ?? Colors.white, borderRadius: BorderRadius.circular(10), boxShadow: const [BoxShadow(color: Color(0x30000000), blurRadius: 2, offset: Offset(0, 1))]) : null,
                          child: Text(e.value, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: e.key == value && colors[e.key] != null && colors[e.key]!.computeLuminance() < .4 ? Colors.white : ink))))))
      ]));
}

class Pick extends StatelessWidget {
  const Pick(this.text, {super.key, required this.selected, required this.onTap, this.icon});
  final String text;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => FilterChip(
      label: Text(text), avatar: icon == null ? null : Icon(icon, size: 16, color: selected ? Colors.white : Theme.of(context).colorScheme.primary),
      selected: selected, showCheckmark: false, onSelected: (_) => onTap(),
      labelStyle: TextStyle(fontSize: 15, color: selected ? Colors.white : ink),
      backgroundColor: Colors.white, selectedColor: Theme.of(context).colorScheme.primary,
      side: BorderSide(color: selected ? Theme.of(context).colorScheme.primary : const Color(0xFFC6D3CD)), shape: const StadiumBorder());
}

class Picks extends StatelessWidget {
  const Picks(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Align(alignment: Alignment.centerLeft, child: Wrap(spacing: 8, runSpacing: 4, children: children));
}

class TagChips extends StatelessWidget {
  const TagChips(this.collection, this.ids, {super.key, this.full = false});
  final Collection collection;
  final Iterable<String> ids;
  final bool full;
  @override
  Widget build(BuildContext context) => Align(
      alignment: Alignment.centerLeft,
      child: Wrap(spacing: 8, runSpacing: 8, children: [
        for (final i in ids)
          if (collection.tag(i) != null)
            Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: const Color(0xFFEAF1EA), borderRadius: BorderRadius.circular(16)),
                child: Text(full ? collection.path(i) : collection.tag(i)!.name, style: const TextStyle(fontSize: 14)))
      ]));
}

class LevelBadge extends StatelessWidget {
  const LevelBadge(this.level, this.text, {super.key});
  final int level;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: [line, softOrange, good][level], borderRadius: BorderRadius.circular(10)),
      child: Text(text, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: [muted, const Color(0xFF6B3A08), Colors.white][level])));
}

/// None, few or a lot for each tag. Tapping the chosen one clears it.
class Amounts extends StatelessWidget {
  const Amounts(this.collection, this.tags, this.values, this.onChanged, {super.key});
  final Collection collection;
  final Iterable<String> tags;
  final Map<String, int> values;
  final VoidCallback onChanged;
  @override
  Widget build(BuildContext context) => Rows([
        for (final t in tags)
          Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(collection.tag(t)?.name ?? '', style: const TextStyle(fontWeight: FontWeight.w500)),
                const SizedBox(height: 6),
                Segments<int>(
                    options: {for (final (i, n) in amountNames.indexed) i: n}, value: values[t],
                    colors: const {0: Color(0xFF6B7A77), 1: Color(0xFFF4C48F), 2: good},
                    onChanged: (n) {
                      values[t] == n ? values.remove(t) : values[t] = n;
                      onChanged();
                    }),
              ]))
      ]);
}

/// A text field that keeps its own controller and follows outside changes.
class Field extends StatefulWidget {
  const Field({super.key, required this.value, required this.onChanged, this.label, this.hint, this.lines = 1, this.number = false, this.maxLength, this.enabled = true});
  final String value;
  final ValueChanged<String> onChanged;
  final String? label, hint;
  final int lines;
  final bool number, enabled;
  final int? maxLength;
  @override
  State<Field> createState() => _FieldState();
}

class _FieldState extends State<Field> {
  late final _text = TextEditingController(text: widget.value);
  @override
  void didUpdateWidget(Field old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value && widget.value != _text.text) _text.text = widget.value;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (widget.label != null) Padding(padding: const EdgeInsets.only(top: 14, bottom: 6), child: Text(widget.label!, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: muted))),
        TextField(
            controller: _text, onChanged: widget.onChanged, enabled: widget.enabled, minLines: widget.lines, maxLines: widget.lines == 1 ? 1 : 8, maxLength: widget.maxLength,
            keyboardType: widget.number ? const TextInputType.numberWithOptions(decimal: true, signed: true) : (widget.lines > 1 ? TextInputType.multiline : null),
            textCapitalization: widget.number ? TextCapitalization.none : TextCapitalization.sentences,
            decoration: InputDecoration(hintText: widget.hint, counterText: '')),
      ]);
}

/// Accepts a comma as the decimal sign. Null for anything unreadable.
double? parseNumber(String s) {
  final v = double.tryParse(s.trim().replaceAll(',', '.'));
  return v != null && v.isFinite ? v : null;
}

/// A form page: Cancel, title, Save.
class FormPage extends StatelessWidget {
  const FormPage({super.key, required this.title, required this.children, this.onSave, this.save = 'Save', this.collection});
  final String title, save;
  final List<Widget> children;
  final VoidCallback? onSave;
  final Collection? collection;
  @override
  Widget build(BuildContext context) => Theme(
      data: collection == null ? Theme.of(context) : appTheme(Color(collection!.color)),
      child: Builder(
          builder: (context) => Scaffold(
              appBar: AppBar(
                  leadingWidth: 90, leading: TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')), title: Text(title),
                  actions: [TextButton(onPressed: onSave, child: Text(save))]),
              body: GestureDetector(
                  onTap: () => FocusScope.of(context).unfocus(),
                  child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: children)))));
}

class DetailPage extends StatelessWidget {
  const DetailPage({super.key, this.title = '', required this.children, this.action, this.onAction, this.collection});
  final String title;
  final List<Widget> children;
  final String? action;
  final VoidCallback? onAction;
  final Collection? collection;
  @override
  Widget build(BuildContext context) => Theme(
      data: collection == null ? Theme.of(context) : appTheme(Color(collection!.color)),
      child: Scaffold(
          appBar: AppBar(title: Text(title), actions: [if (action != null) TextButton(onPressed: onAction, child: Text(action!))]),
          body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: children)));
}

class BigTitle extends StatelessWidget {
  const BigTitle(this.text, {super.key, this.size = 28});
  final String text;
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(header: true, child: Text(text, style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, height: 1.15)));
}

Future<T?> openPage<T>(BuildContext context, Widget page) => Navigator.push<T>(context, MaterialPageRoute(builder: (_) => page));

/// Sheet that grows with its content and scrolls when it is too tall.
Future<T?> openSheet<T>(BuildContext context, WidgetBuilder builder, {Collection? collection}) => showModalBottomSheet<T>(
    context: context, isScrollControlled: true, useSafeArea: true,
    builder: (context) => Theme(
        data: collection == null ? Theme.of(context) : appTheme(Color(collection.color)),
        child: Builder(builder: (context) => Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
            child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), child: SafeArea(top: false, child: builder(context)))))));

class SheetTitle extends StatelessWidget {
  const SheetTitle(this.text, {super.key, this.action = 'Done', this.onAction});
  final String text, action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Semantics(header: true, child: Text(text, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)))),
        TextButton(onPressed: onAction ?? () => Navigator.pop(context), child: Text(action)),
      ]);
}

void toast(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..clearSnackBars()
  ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));

Future<bool> confirm(BuildContext context, String title, String text, String yes) async =>
    await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(title: Text(title), content: Text(text), actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
              TextButton(style: TextButton.styleFrom(foregroundColor: danger), onPressed: () => Navigator.pop(context, true), child: Text(yes)),
            ])) ??
    false;

String awayText(AppState s, Place p) => s.distanceTo(p) == null ? 'Distance unavailable' : '${distanceText(s.distanceTo(p)!)} away';

class PhotoView extends StatelessWidget {
  const PhotoView(this.file, {super.key, this.fit = BoxFit.cover, this.width});
  final File file;
  final BoxFit fit;
  final double? width;
  @override
  Widget build(BuildContext context) => Image.file(file, fit: fit, width: width, cacheWidth: width == null ? null : (width! * 3).round(),
      errorBuilder: (_, _, _) => const ColoredBox(color: line, child: Center(child: Icon(Icons.broken_image_outlined, color: muted))));
}
