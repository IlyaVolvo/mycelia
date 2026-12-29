import 'package:flutter/material.dart';

import '../core/logic.dart';
import '../core/models.dart';
import 'common.dart';
import 'suggest.dart';

/// The tag tree of a collection, by category, with folding branches.
class TagTree extends StatefulWidget {
  const TagTree({super.key, required this.collection, required this.row, this.opened = const {}});
  final Collection collection;

  /// Tags whose parents start unfolded.
  final Set<String> opened;
  final Widget Function(Tag tag, Widget label) row;
  @override
  State<TagTree> createState() => _TagTreeState();
}

class _TagTreeState extends State<TagTree> {
  late final Set<String> _open = {for (final i in widget.opened) for (final t in widget.collection.lineage(i).skip(1)) t.id};

  List<Widget> _branch(String category, String? parent, int depth) => [
        for (final t in widget.collection.children(category, parent)) ...[
          Row(children: [
            SizedBox(width: depth * 20.0),
            if (widget.collection.children(category, t.id).isNotEmpty)
              IconButton(
                  tooltip: _open.contains(t.id) ? 'Hide tags under ${t.name}' : 'Show tags under ${t.name}',
                  onPressed: () => setState(() => _open.remove(t.id) ? null : _open.add(t.id)),
                  icon: Icon(_open.contains(t.id) ? Icons.expand_more : Icons.chevron_right))
            else
              const SizedBox(width: 48),
            Expanded(child: widget.row(t, Padding(padding: const EdgeInsets.symmetric(vertical: 13), child: Text(t.name)))),
          ]),
          if (_open.contains(t.id)) ..._branch(category, t.id, depth + 1),
        ]
      ];

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final c in widget.collection.categories) ...[
          Heading(c.name),
          Rows(switch (_branch(c.id, null, 0)) { [] => const [ListTile(title: Text('No tags yet', style: TextStyle(color: muted)))], final rows => rows }),
        ]
      ]);
}

class TagCheckTree extends StatelessWidget {
  const TagCheckTree({super.key, required this.collection, required this.selected, required this.onChanged, this.includesUnder = false});
  final Collection collection;
  final Set<String> selected;
  final VoidCallback onChanged;

  /// Show tags under a selected one as included.
  final bool includesUnder;
  @override
  Widget build(BuildContext context) => TagTree(
      collection: collection, opened: {...selected},
      row: (t, label) {
        final on = selected.contains(t.id), via = !on && includesUnder && collection.lineage(t.id).skip(1).any((x) => selected.contains(x.id));
        return Semantics(
            checked: on,
            child: InkWell(
                onTap: () {
                  selected.remove(t.id) ? null : selected.add(t.id);
                  onChanged();
                },
                child: Row(children: [
                  Expanded(child: label),
                  if (via) const Text('included', style: TextStyle(fontSize: 13, color: muted)),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Icon(on || via ? Icons.check_circle : Icons.circle_outlined, color: on ? Theme.of(context).colorScheme.primary : (via ? const Color(0xFF8FB3AE) : const Color(0xFFB9C7C1)))),
                ])));
      });
}

/// Lets the user change [selected] in place.
Future<void> pickTags(BuildContext context, Collection c, Set<String> selected, {String title = 'Tags', bool includesUnder = false}) => openSheet<void>(
    context,
    (context) => StatefulBuilder(
        builder: (context, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SheetTitle(title),
              TagCheckTree(key: ValueKey(c.tags.length), collection: c, selected: selected, includesUnder: includesUnder, onChanged: () => set(() {})),
              const SizedBox(height: 16),
              SoftButton('New tag', icon: Icons.add, onPressed: () async {
                final id = await openPage<String>(context, TagEditor(c));
                if (id != null) set(() => selected.add(id));
              }),
            ])),
    collection: c);

class TagsPage extends StatelessWidget {
  const TagsPage(this.collection, {super.key});
  final Collection collection;
  @override
  Widget build(BuildContext context) {
    AppScope.of(context);
    return DetailPage(title: 'Tags', collection: collection, action: 'New', onAction: () => openPage<String>(context, TagEditor(collection)), children: [
      OwnerLine(collection),
      const SizedBox(height: 6),
      const Note('Tags can sit under other tags. Rules and filters for a tag include everything under it.'),
      TagTree(
          collection: collection,
          row: (t, label) => Row(children: [
                Expanded(child: InkWell(onTap: () => openPage<String>(context, TagEditor(collection, tag: t)), child: label)),
                Text('${collection.places.where((p) => matchesTags(collection, p.tags, {t.id})).length}', style: const TextStyle(color: muted)),
                IconButton(tooltip: 'Add a tag under ${t.name}', icon: const Icon(Icons.add), onPressed: () => openPage<String>(context, TagEditor(collection, parent: t))),
              ])),
    ]);
  }
}

/// Returns the id of the saved tag.
class TagEditor extends StatefulWidget {
  const TagEditor(this.collection, {super.key, this.tag, this.parent});
  final Collection collection;
  final Tag? tag, parent;
  @override
  State<TagEditor> createState() => _TagEditorState();
}

class _TagEditorState extends State<TagEditor> {
  Collection get c => widget.collection;
  late String _name = widget.tag?.name ?? '';
  late String _category = widget.tag?.categoryId ?? widget.parent?.categoryId ?? c.categories.first.id;
  late String? _parent = widget.tag?.parentId ?? widget.parent?.id;

  bool get _taken => c.tags.any((t) => t.id != widget.tag?.id && t.categoryId == _category && t.parentId == _parent && t.name.toLowerCase() == _name.trim().toLowerCase());

  void _save() {
    final t = widget.tag ?? Tag(id: newId(), name: '', categoryId: _category);
    t
      ..name = _name.trim()
      ..categoryId = _category
      ..parentId = _parent;
    AppScope.read(context).saveTag(c, t);
    Navigator.pop(context, t.id);
  }

  @override
  Widget build(BuildContext context) {
    AppScope.of(context);
    final t = widget.tag;
    final where = [c.categories.firstWhere((x) => x.id == _category).name, if (_parent != null) ...c.lineage(_parent!).reversed.map((x) => x.name)];
    return FormPage(title: t == null ? 'New tag' : 'Edit tag', collection: c, onSave: _name.trim().isEmpty || _taken ? null : _save, children: [
      OwnerLine(c),
      Field(label: 'Name', value: _name, hint: 'Tag name', onChanged: (v) => setState(() => _name = v)),
      if (_taken) const Padding(padding: EdgeInsets.only(top: 6), child: Note('There is already a tag with this name here.')),
      Heading('Goes under', action: 'Change', onAction: () => openSheet<void>(context, (context) => _parentSheet(context), collection: c)),
      Rows([
        Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final (i, n) in [...where, _name.trim().isEmpty ? 'New tag' : _name.trim()].indexed)
                Padding(padding: EdgeInsets.only(left: i * 20.0, top: 3, bottom: 3), child: Text('${i > 0 ? '└ ' : ''}$n', style: TextStyle(fontWeight: i == where.length ? FontWeight.w700 : FontWeight.w400)))
            ]))
      ]),
      if (t != null) ...[
        const SizedBox(height: 16),
        Rows([
          ListTile(
              title: const Text('Best conditions'), subtitle: Text(t.best != null ? 'Set for this tag' : bestFor(c, t.id) != null ? 'Uses those of the tag above' : 'Not set. Suggest needs them'), trailing: const Icon(Icons.chevron_right),
              onTap: () => openPage<void>(context, BestConditionsPage(c, t)))
        ]),
        const SizedBox(height: 24),
        SoftButton('Delete tag', color: danger, onPressed: () async {
          final app = AppScope.read(context), n = c.places.where((p) => p.tags.contains(t.id)).length, under = c.tags.where((x) => x.parentId == t.id).length;
          if (!await confirm(context, 'Delete ${t.name}?', '${n == 0 ? 'No places use it.' : 'It is removed from ${count(n, 'place')}.'}${under == 0 ? '' : ' ${count(under, 'tag')} under it move up one level.'} The amounts recorded for it are removed too.', 'Delete')) return;
          app.deleteTag(c, t);
          if (context.mounted) Navigator.pop(context);
        }),
      ],
    ]);
  }

  Widget _parentSheet(BuildContext context) {
    void choose(String category, String? parent) {
      setState(() {
        _category = category;
        _parent = parent;
      });
      Navigator.pop(context);
    }

    // A tag cannot go under itself.
    bool blocked(Tag x) => widget.tag != null && c.isUnder(x.id, widget.tag!.id);
    Widget mark(bool on) => Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Icon(on ? Icons.check_circle : Icons.circle_outlined, color: on ? Theme.of(context).colorScheme.primary : const Color(0xFFB9C7C1)));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SheetTitle('Goes under'),
      Rows([for (final k in c.categories) ListTile(title: Text(k.name), subtitle: const Text('Top level'), trailing: mark(k.id == _category && _parent == null), onTap: () => choose(k.id, null))]),
      TagTree(
          collection: c, opened: {?_parent},
          row: (x, label) => Opacity(opacity: blocked(x) ? .4 : 1, child: InkWell(onTap: blocked(x) ? null : () => choose(x.categoryId, x.id), child: Row(children: [Expanded(child: label), mark(_parent == x.id)])))),
    ]);
  }
}
