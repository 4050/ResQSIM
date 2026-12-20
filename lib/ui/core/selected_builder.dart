import 'package:flutter/widgets.dart';

/// Only rebuild for changes to the selected immutable value or parent updates.
class SelectedBuilder<T> extends StatefulWidget {
  const SelectedBuilder({super.key, required this.source, required this.select, required this.builder});

  final Listenable source;
  final T Function() select;
  final Widget Function(BuildContext, T) builder;

  @override
  State<SelectedBuilder<T>> createState() => _SelectedBuilderState<T>();
}

class _SelectedBuilderState<T> extends State<SelectedBuilder<T>> {
  late T _value;

  @override
  void initState() {
    super.initState();
    _value = widget.select();
    widget.source.addListener(_refresh);
  }

  void _refresh() {
    final next = widget.select();
    if (_value != next) setState(() => _value = next);
  }

  @override
  void didUpdateWidget(SelectedBuilder<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.source, widget.source)) {
      oldWidget.source.removeListener(_refresh);
      widget.source.addListener(_refresh);
    }
    _value = widget.select();
  }

  @override
  void dispose() {
    widget.source.removeListener(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _value);
}
