import 'package:uuid/uuid.dart';

const _uuid = Uuid();

/// New random UUID v4 for every record.
String newId() => _uuid.v4();
