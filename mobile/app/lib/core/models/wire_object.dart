/// Strict reads at the network and durable queue boundaries. Diagnostics never
/// contain the value, which may include a URL or user data.
typedef WireObject = Map<String, dynamic>;

extension WireFields on WireObject {
  T field<T extends Object>(String name) {
    final value = this[name];
    if (value is T) return value;
    throw FormatException('Invalid $name');
  }

  T? optional<T extends Object>(String name) =>
      this[name] == null ? null : field<T>(name);

  String identifier(String name) {
    final value = field<String>(name);
    if (value.isEmpty) throw FormatException('Missing $name');
    return value;
  }

  List<T> objects<T>(String name, T Function(WireObject) parse) => [
    for (final item in field<List>(name))
      if (item is WireObject)
        parse(item)
      else
        throw FormatException('Invalid $name item'),
  ];

  T? nested<T>(String name, T Function(WireObject) parse) =>
      this[name] == null ? null : parse(field<WireObject>(name));
}
