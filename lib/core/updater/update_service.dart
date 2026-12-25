import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:ulak_updater/ulak_updater.dart';

/// Progress callback: [received] bytes downloaded out of [total] (0 = unknown).
typedef UpdateProgressCallback = void Function(int received, int total);

/// Factory used to create the HTTP client (injectable for tests).
typedef UpdateClientFactory = http.Client Function();

/// Resolves the directory where verified APKs are cached (injectable for tests).
typedef UpdateCacheDirectoryProvider = Future<Directory> Function();

/// Outcome of asking Android to launch the package installer.
enum UpdateInstallStatus {
  /// The system installer was opened.
  started,

  /// The user must first allow "install unknown apps" for NoteKu.
  permissionRequired,
}

/// Error raised by any step of the update flow. [message] is user-facing.
class UpdateException implements Exception {
  const UpdateException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => 'UpdateException: $message';
}

/// Version payload served by `GET {baseUrl}/v1/version`.
class UpdateInfo {
  const UpdateInfo({
    required this.versionCode,
    required this.versionName,
    required this.apkUrl,
    required this.sha256,
    required this.releaseNotes,
    required this.forceUpdate,
    required this.fileSize,
  });

  final int versionCode;
  final String versionName;
  final String apkUrl;
  final String sha256;
  final String releaseNotes;
  final bool forceUpdate;
  final int fileSize;

  String get normalizedSha256 => sha256.trim().toLowerCase();

  /// Parses and validates the release manifest (see README for the contract).
  factory UpdateInfo.fromJson(Map<String, dynamic> json) {
    final versionCode = _readInt(json['versionCode'], 'versionCode');
    if (versionCode <= 0) {
      throw const FormatException('versionCode harus lebih besar dari 0');
    }
    final versionName = _readString(json['versionName'], 'versionName');
    final apkUrl = _readString(json['apkUrl'], 'apkUrl');
    final sha = _readString(json['sha256'], 'sha256').toLowerCase();
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(sha)) {
      throw const FormatException('sha256 harus 64 karakter heksadesimal');
    }
    final notes = json['releaseNotes'];
    final fileSizeRaw = json['fileSize'];
    final forceRaw = json['forceUpdate'];
    return UpdateInfo(
      versionCode: versionCode,
      versionName: versionName,
      apkUrl: apkUrl,
      sha256: sha,
      releaseNotes: notes == null ? '' : _readString(notes, 'releaseNotes', trim: false),
      forceUpdate: forceRaw == null ? false : _readBool(forceRaw, 'forceUpdate'),
      fileSize: fileSizeRaw == null ? 0 : _readInt(fileSizeRaw, 'fileSize'),
    );
  }

  static int _readInt(Object? raw, String field) {
    if (raw is num) return raw.toInt();
    if (raw is String) {
      final parsed = int.tryParse(raw.trim());
      if (parsed != null) return parsed;
    }
    throw FormatException('Field "$field" harus berupa angka');
  }

  static String _readString(Object? raw, String field, {bool trim = true}) {
    if (raw is! String) {
      throw FormatException('Field "$field" harus berupa teks');
    }
    final value = trim ? raw.trim() : raw;
    if (trim && value.isEmpty) {
      throw FormatException('Field "$field" tidak boleh kosong');
    }
    return value;
  }

  static bool _readBool(Object? raw, String field) {
    if (raw is bool) return raw;
    if (raw is num) return raw != 0;
    if (raw is String) {
      final value = raw.trim().toLowerCase();
      if (value == 'true' || value == '1') return true;
      if (value == 'false' || value == '0') return false;
    }
    throw FormatException('Field "$field" harus berupa boolean');
  }
}

/// HTTPS release check, APK cache + download, SHA-256 verification and install.
///
/// Security rules (ADR-06):
///  * the base URL and the APK URL must use HTTPS on the same host;
///  * every APK (fresh download or cached file) is verified against the
///    SHA-256 from the manifest before the installer is invoked;
///  * a mismatching download is deleted immediately.
class UpdateService {
  UpdateService({
    UlakUpdaterConfig? config,
    UpdateClientFactory? clientFactory,
    UpdateCacheDirectoryProvider? cacheDirectoryProvider,
  })  : _config = config,
        _clientFactory = clientFactory ?? http.Client.new,
        _cacheDirectoryProvider =
            cacheDirectoryProvider ?? _defaultCacheDirectory;

  /// Shared instance used by the UI for version info and APK installs.
  static final UpdateService instance = UpdateService();

  final UlakUpdaterConfig? _config;
  final UpdateClientFactory _clientFactory;
  final UpdateCacheDirectoryProvider _cacheDirectoryProvider;

  /// Installed app version as reported by Android's PackageManager.
  Future<UlakVersionInfo> currentVersionInfo() =>
      UlakUpdater.instance.getVersionInfo();

  /// Active config (falls back to the one given to [UlakUpdater.init]).
  UlakUpdaterConfig get config => _config ?? UlakUpdater.instance.config;

  static Future<Directory> _defaultCacheDirectory() async {
    final base = await getTemporaryDirectory();
    final dir = Directory(p.join(base.path, 'ulak_updates'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Uri _requireHttpsBase() {
    final raw = config.baseUrl.trim();
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.host.isEmpty || !uri.hasScheme) {
      throw UpdateException('URL server pembaruan tidak valid: $raw');
    }
    if (uri.scheme.toLowerCase() != 'https') {
      throw const UpdateException('Pembaruan hanya diizinkan melalui HTTPS.');
    }
    return uri;
  }

  /// Resolves [apkUrl] against [base] and enforces HTTPS + same host.
  static Uri resolveApkUri(Uri base, String apkUrl) {
    final value = apkUrl.trim();
    if (value.isEmpty) {
      throw const UpdateException('URL APK pada manifest kosong.');
    }
    final parsed = Uri.tryParse(value);
    if (parsed == null) {
      throw UpdateException('URL APK tidak valid: $apkUrl');
    }
    final resolved = parsed.hasScheme ? parsed : base.resolve(value);
    if (resolved.scheme.toLowerCase() != 'https') {
      throw const UpdateException('URL APK harus menggunakan HTTPS.');
    }
    if (resolved.host.toLowerCase() != base.host.toLowerCase() ||
        resolved.port != base.port) {
      throw const UpdateException(
        'URL APK harus berasal dari host yang sama dengan server pembaruan.',
      );
    }
    return resolved;
  }

  /// Checks `GET /v1/version`. Returns null when the app is already up to date.
  Future<UpdateInfo?> checkForUpdate({int? currentVersionCode}) async {
    final base = _requireHttpsBase();
    final root = base.toString().replaceFirst(RegExp(r'/+$'), '');
    final versionUri = Uri.parse('$root/v1/version');
    final client = _clientFactory();
    try {
      final response = await client
          .get(versionUri, headers: const {'Accept': 'application/json'})
          .timeout(config.checkTimeout);
      if (response.statusCode != 200) {
        throw UpdateException(
          'Server pembaruan membalas HTTP ${response.statusCode}.',
        );
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map) {
        throw const FormatException('Respons version bukan objek JSON.');
      }
      final info = UpdateInfo.fromJson(Map<String, dynamic>.from(decoded));
      final installed = currentVersionCode ??
          (await UlakUpdater.instance.getVersionInfo()).versionCode;
      return info.versionCode > installed ? info : null;
    } on UpdateException {
      rethrow;
    } on TimeoutException catch (error) {
      throw UpdateException(
        'Pemeriksaan pembaruan melebihi batas waktu.',
        cause: error,
      );
    } on IOException catch (error) {
      throw UpdateException(
        'Tidak dapat terhubung ke server pembaruan.',
        cause: error,
      );
    } on http.ClientException catch (error) {
      throw UpdateException(
        'Koneksi pembaruan gagal: ${error.message}',
        cause: error,
      );
    } on FormatException catch (error) {
      throw UpdateException(
        'Data pembaruan tidak valid: ${error.message}',
        cause: error,
      );
    } finally {
      client.close();
    }
  }

  /// Deterministic cache location for [info]: `noteku-v<name>-<code>.apk`.
  Future<File> cacheFileFor(UpdateInfo info) async {
    final dir = await _cacheDirectoryProvider();
    if (!await dir.exists()) await dir.create(recursive: true);
    final safeVersion =
        info.versionName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return File(p.join(dir.path, 'noteku-v$safeVersion-${info.versionCode}.apk'));
  }

  /// Computes the lowercase hex SHA-256 of [file] using streaming reads.
  static Future<String> sha256File(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  /// Returns the cached APK when present AND matching [UpdateInfo.sha256].
  /// A stale/corrupt file is deleted and `null` is returned.
  Future<File?> verifyCachedApk(UpdateInfo info) async {
    final file = await cacheFileFor(info);
    if (!await file.exists()) return null;
    try {
      final digest = await sha256File(file);
      if (digest == info.normalizedSha256) return file;
    } catch (_) {
      // Fall through: treat unreadable files as corrupt.
    }
    try {
      await file.delete();
    } catch (_) {
      // Best effort cleanup.
    }
    return null;
  }

  /// Reuses a verified cached APK or downloads a fresh one.
  Future<File> obtainVerifiedApk(
    UpdateInfo info, {
    UpdateProgressCallback? onProgress,
  }) async {
    final cached = await verifyCachedApk(info);
    if (cached != null) return cached;
    return downloadApk(info, onProgress: onProgress);
  }

  /// Downloads the APK into a temporary `.part` file, verifies SHA-256 and
  /// only then promotes it to the final cache path.
  Future<File> downloadApk(
    UpdateInfo info, {
    UpdateProgressCallback? onProgress,
  }) async {
    final base = _requireHttpsBase();
    final apkUri = resolveApkUri(base, info.apkUrl);
    final target = await cacheFileFor(info);
    final part = File('${target.path}.part');
    if (await part.exists()) await part.delete();

    final client = _clientFactory();
    IOSink? sink;
    try {
      final request = http.Request('GET', apkUri);
      request.headers['Accept'] = 'application/octet-stream';
      final response = await client.send(request);
      if (response.statusCode != 200) {
        throw UpdateException(
          'Gagal mengunduh APK (HTTP ${response.statusCode}).',
        );
      }
      final total = response.contentLength ?? info.fileSize;
      var received = 0;
      onProgress?.call(0, total);
      sink = part.openWrite();
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
      }
      await sink.flush();
      await sink.close();
      sink = null;

      final digest = await sha256File(part);
      if (digest != info.normalizedSha256) {
        await _safeDelete(part);
        throw const UpdateException(
          'Verifikasi SHA-256 gagal. Berkas APK tidak valid dan telah dihapus.',
        );
      }
      if (await target.exists()) await target.delete();
      return await part.rename(target.path);
    } on UpdateException {
      rethrow;
    } catch (error) {
      throw UpdateException('Gagal mengunduh pembaruan: $error', cause: error);
    } finally {
      if (sink != null) {
        try {
          await sink.close();
        } catch (_) {
          // Ignore close errors on a failed download.
        }
      }
      client.close();
      if (await part.exists()) await _safeDelete(part);
    }
  }

  Future<void> _safeDelete(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Best effort cleanup.
    }
  }

  /// True when Android allows NoteKu to install packages from unknown sources.
  Future<bool> canInstallPackages() => UlakUpdater.instance.canInstallPackages();

  /// Opens the system "Install unknown apps" screen for NoteKu.
  Future<void> openInstallPermissionSettings() =>
      UlakUpdater.instance.openInstallPermissionSettings();

  /// Launches the package installer for a verified [apk].
  ///
  /// Returns [UpdateInstallStatus.permissionRequired] when the user still has
  /// to grant "install unknown apps"; the caller should then guide the user to
  /// Settings with [openInstallPermissionSettings].
  Future<UpdateInstallStatus> installApk(File apk) async {
    if (!await apk.exists()) {
      throw const UpdateException('Berkas APK tidak ditemukan.');
    }
    if (!await canInstallPackages()) {
      return UpdateInstallStatus.permissionRequired;
    }
    try {
      await UlakUpdater.instance.installApk(apk.path);
      return UpdateInstallStatus.started;
    } on PlatformException catch (error) {
      if (error.code == 'permission_required') {
        return UpdateInstallStatus.permissionRequired;
      }
      throw UpdateException(
        'Tidak dapat membuka pemasang paket: ${error.message ?? error.code}',
        cause: error,
      );
    } on MissingPluginException catch (error) {
      throw UpdateException(
        'Pemasang paket tidak tersedia di perangkat ini.',
        cause: error,
      );
    }
  }
}
