import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

part 'app_database.g.dart';

/// Sync-ready table storing key-value application settings.
class SettingsEntries extends Table {
  TextColumn get id => text()();

  TextColumn get key => text().unique()();

  TextColumn get value => text()();

  DateTimeColumn get updatedAt => dateTime()();

  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  TextColumn get deviceId => text().withDefault(const Constant('local'))();

  IntColumn get schemaVersion => integer().withDefault(const Constant(1))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Sync-ready table storing local or authenticated user profiles.
@DataClassName('UserProfileRow')
class UserProfiles extends Table {
  TextColumn get id => text()();

  TextColumn get displayName => text()();

  BoolColumn get isGuest => boolean().withDefault(const Constant(true))();

  TextColumn get email => text().nullable()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  TextColumn get deviceId => text().withDefault(const Constant('local'))();

  IntColumn get schemaVersion => integer().withDefault(const Constant(2))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Sync-ready table storing recorded patent search history entries.
@DataClassName('SearchHistoryRow')
class SearchHistoryEntries extends Table {
  TextColumn get id => text()();

  TextColumn get query => text()();

  TextColumn get mode => text()();

  TextColumn get filtersJson => text().nullable()();

  IntColumn get resultCount => integer().withDefault(const Constant(0))();

  BoolColumn get pinned => boolean().withDefault(const Constant(false))();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  TextColumn get deviceId => text().withDefault(const Constant('local'))();

  IntColumn get schemaVersion => integer().withDefault(const Constant(2))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Sync-ready table storing bookmarked patents.
@DataClassName('FavoriteRow')
class FavoriteEntries extends Table {
  TextColumn get id => text()();

  TextColumn get patentId => text().unique()();

  TextColumn get patentNumber => text()();

  TextColumn get title => text()();

  TextColumn get collectionId => text().nullable()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  TextColumn get deviceId => text().withDefault(const Constant('local'))();

  IntColumn get schemaVersion => integer().withDefault(const Constant(2))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Sync-ready table storing user-defined patent collections.
@DataClassName('CollectionRow')
class CollectionEntries extends Table {
  TextColumn get id => text()();

  TextColumn get name => text()();

  TextColumn get description => text().nullable()();

  TextColumn get colorHex => text().nullable()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  TextColumn get deviceId => text().withDefault(const Constant('local'))();

  IntColumn get schemaVersion => integer().withDefault(const Constant(2))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Sync-ready table storing user notes attached to patents.
@DataClassName('NoteRow')
class NoteEntries extends Table {
  TextColumn get id => text()();

  TextColumn get patentId => text()();

  TextColumn get content => text()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  TextColumn get deviceId => text().withDefault(const Constant('local'))();

  IntColumn get schemaVersion => integer().withDefault(const Constant(2))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Sync-ready table storing saved search presets.
@DataClassName('SavedSearchRow')
class SavedSearchEntries extends Table {
  TextColumn get id => text()();

  TextColumn get name => text()();

  TextColumn get query => text()();

  TextColumn get mode => text()();

  TextColumn get filtersJson => text().nullable()();

  DateTimeColumn get lastRunAt => dateTime().nullable()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  TextColumn get deviceId => text().withDefault(const Constant('local'))();

  IntColumn get schemaVersion => integer().withDefault(const Constant(2))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Sync-ready table caching translated patent text segments.
@DataClassName('TranslationCacheRow')
class TranslationCacheEntries extends Table {
  TextColumn get id => text()();

  TextColumn get sourceHash => text()();

  TextColumn get sourceLang => text()();

  TextColumn get targetLang => text()();

  TextColumn get sourceText => text()();

  TextColumn get translatedText => text()();

  TextColumn get engine => text()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  TextColumn get deviceId => text().withDefault(const Constant('local'))();

  IntColumn get schemaVersion => integer().withDefault(const Constant(2))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => <Set<Column<Object>>>[
        <Column<Object>>{sourceHash, sourceLang, targetLang, engine},
      ];
}

/// Sync-ready table caching serialized patent documents offline.
@DataClassName('PatentCacheRow')
class PatentCacheEntries extends Table {
  TextColumn get id => text()();

  TextColumn get patentKey => text().unique()();

  TextColumn get patentJson => text()();

  DateTimeColumn get expiresAt => dateTime().nullable()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  TextColumn get deviceId => text().withDefault(const Constant('local'))();

  IntColumn get schemaVersion => integer().withDefault(const Constant(2))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Primary local SQLite database for Patent Search powered by drift.
@DriftDatabase(
  tables: <Type>[
    SettingsEntries,
    UserProfiles,
    SearchHistoryEntries,
    FavoriteEntries,
    CollectionEntries,
    NoteEntries,
    SavedSearchEntries,
    TranslationCacheEntries,
    PatentCacheEntries,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  static const Uuid _uuid = Uuid();

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) => m.createAll(),
        onUpgrade: (Migrator m, int from, int to) async {
          if (from < 2) {
            await m.createTable(userProfiles);
            await m.createTable(searchHistoryEntries);
            await m.createTable(favoriteEntries);
            await m.createTable(collectionEntries);
            await m.createTable(noteEntries);
            await m.createTable(savedSearchEntries);
            await m.createTable(translationCacheEntries);
            await m.createTable(patentCacheEntries);
          }
        },
      );

  /// Returns the active (non-deleted) setting value for [key], or `null`.
  Future<String?> getSetting(String key) async {
    final query = select(settingsEntries)
      ..where((t) => t.key.equals(key) & t.deleted.equals(false));
    final row = await query.getSingleOrNull();
    return row?.value;
  }

  /// Inserts or updates [key] with [value], reviving any soft-deleted entry.
  Future<void> setSetting(
    String key,
    String value, {
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    await into(settingsEntries).insert(
      SettingsEntriesCompanion.insert(
        id: _uuid.v4(),
        key: key,
        value: value,
        updatedAt: now,
        deleted: const Value<bool>(false),
        deviceId: Value<String>(deviceId),
        schemaVersion: const Value<int>(1),
      ),
      onConflict: DoUpdate(
        (old) => SettingsEntriesCompanion(
          value: Value<String>(value),
          updatedAt: Value<DateTime>(now),
          deleted: const Value<bool>(false),
          deviceId: Value<String>(deviceId),
        ),
        target: <Column<Object>>[settingsEntries.key],
      ),
    );
  }

  /// Watches the active (non-deleted) value for [key].
  Stream<String?> watchSetting(String key) {
    final query = select(settingsEntries)
      ..where((t) => t.key.equals(key) & t.deleted.equals(false));
    return query.watchSingleOrNull().map((row) => row?.value);
  }

  /// Soft-deletes [key] by marking `deleted = true` and updating timestamp.
  Future<void> removeSetting(
    String key, {
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    await (update(settingsEntries)
          ..where((t) => t.key.equals(key) & t.deleted.equals(false)))
        .write(
      SettingsEntriesCompanion(
        deleted: const Value<bool>(true),
        updatedAt: Value<DateTime>(now),
        deviceId: Value<String>(deviceId),
      ),
    );
  }

  /// Returns all active (non-deleted) settings as a key-value map.
  Future<Map<String, String>> getAllSettings() async {
    final query = select(settingsEntries)
      ..where((t) => t.deleted.equals(false));
    final rows = await query.get();
    return <String, String>{
      for (final row in rows) row.key: row.value,
    };
  }
}
