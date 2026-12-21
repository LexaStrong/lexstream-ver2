import 'package:lexstream/core/app/env.dart';
import 'package:lexstream/core/app/logging.dart';
import 'package:lexstream/core/stubs/discord_rpc_export.dart';

class DiscordDesktopRPC {
  final _discord = DiscordRPC();
  bool _isInitialized = false;
  bool _isDiscordOpen = false;

  Future<void> initiateConnection() async {
    try {
      await _discord.initialize(LexStreamEnvironment.discordApplicationId);

      _discord.onError.listen((e) => Logs.app.log(e.message));

      _discord.onReady.listen((val) {
        Logs.app.log("[RPC] Client connected as ${val.user.username}.");
      });

      _isDiscordOpen = true;
    } on DiscordNotRunningException catch (_) {
      Logs.app.log("[RPC] Discord is not running...");
      _isDiscordOpen = false;
    } catch (err) {
      Logs.app.log("[RPC] " + err.toString());
    }
    _isInitialized = true;
  }

  Future<void> updatePresence(DiscordPresence presence) async {
    if (!_isInitialized) {
      await initiateConnection();
    }

    if (!_isDiscordOpen) {
      return;
    }

    await _discord.setPresence(presence);
  }

  Future<void> clearPresence() => _discord.clearPresence();

  Future<void> dispose() => _discord.dispose();
}
