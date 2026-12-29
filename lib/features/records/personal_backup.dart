import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../compass/building_facing.dart';
import '../family/family_store.dart';
import '../house/house_model.dart';
import '../personal/profile.dart';

/// 備份檔裡紀錄以外的資料：生日、家人、宅盤（含平面圖照片）、建築座向地點與每間房子綁定的地點。
/// 還原只補沒有的，不覆蓋新手機上已經設好的資料。
class PersonalBackup {
  PersonalBackup._();

  /// 平面圖照片超過這個大小就不放進備份（房間標記仍會還原）。
  static const maxPhotoBytes = 4 * 1024 * 1024;

  /// 收集；都沒有時回傳空的 Map。[photos]＝false 供測試。
  static Future<Map<String, Object?>> collect({bool photos = true}) async {
    final profile = await Profile.load();
    final family = await FamilyStore.load();
    final houses = (await HouseStore.all()).where((h) => !h.isEmpty || h.name.isNotEmpty).toList();
    final buildings = await BuildingStore.load();
    final houseJson = <Map<String, Object?>>[];
    final bind = <String, String>{};
    for (final h in houses) {
      final j = h.toJson();
      final plan = j['plan'];
      if (plan is Map<String, Object?>) {
        final path = plan.remove('img'); // 路徑換手機就失效，改放照片內容
        if (photos && path is String) {
          try {
            final f = File(path);
            if (await f.length() <= maxPhotoBytes) plan['photo'] = base64Encode(await f.readAsBytes());
          } catch (_) {}
        }
      }
      houseJson.add(j);
      final b = await BuildingStore.buildingOfHouse(h.id);
      if (b != null) bind[h.id] = b;
    }
    return {
      if (profile != null) 'profile': profile.toJson(),
      if (family.isNotEmpty) 'family': [for (final m in family) m.toJson()],
      if (houseJson.isNotEmpty) 'houses': houseJson,
      if (buildings.isNotEmpty) 'buildings': [for (final b in buildings) b.toJson()],
      if (bind.isNotEmpty) 'houseBuildings': bind,
    };
  }

  /// 還原，回傳有沒有加入任何資料。單項壞掉時略過那一項。
  static Future<bool> restore(Map<String, Object?> data, {Future<Directory> Function()? directory}) async {
    var added = false;
    List<Object?> list(String k) => data[k] is List ? data[k] as List<Object?> : const [];

    final profile = Profile.fromJson(data['profile']);
    if (profile != null && await Profile.load() == null) {
      await profile.save();
      added = true;
    }

    final family = await FamilyStore.load();
    final members = list('family').map(FamilyMember.fromJson).whereType<FamilyMember>();
    final newMembers = [for (final m in members) if (!family.any((x) => x.id == m.id)) m];
    if (newMembers.isNotEmpty) {
      await FamilyStore.save([...family, ...newMembers]);
      added = true;
    }

    final buildings = await BuildingStore.load();
    final newBuildings = [
      for (final b in list('buildings').map(BuildingFacing.fromJson).whereType<BuildingFacing>())
        if (!buildings.any((x) => x.id == b.id)) b,
    ];
    if (newBuildings.isNotEmpty) {
      await BuildingStore.save([...buildings, ...newBuildings]);
      added = true;
    }

    final have = {for (final h in await HouseStore.all()) h.id};
    final houses = <House>[];
    for (final raw in list('houses')) {
      try {
        final j = (raw as Map).cast<String, Object?>();
        final h = House.fromJson(j);
        if (j['id'] is! String || have.contains(h.id)) continue;
        final photo = j['plan'] is Map ? (j['plan'] as Map)['photo'] : null;
        h.plan?.imagePath = null;
        if (photo is String && h.plan != null) {
          final dir = await (directory ?? getApplicationDocumentsDirectory)();
          final f = File('${dir.path}/house_plan_${DateTime.now().microsecondsSinceEpoch}.jpg');
          await f.writeAsBytes(base64Decode(photo));
          h.plan!.imagePath = f.path;
        }
        houses.add(h);
      } catch (_) {}
    }
    if (houses.isNotEmpty) {
      await HouseStore.addAll(houses);
      added = true;
    }

    final bind = data['houseBuildings'];
    if (bind is Map) {
      for (final h in houses) {
        final b = bind[h.id];
        if (b is String) await BuildingStore.bindHouse(h.id, b);
      }
    }
    return added;
  }
}
