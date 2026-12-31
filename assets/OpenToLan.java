import net.fabricmc.api.ClientModInitializer;
import net.fabricmc.fabric.api.client.networking.v1.ClientPlayConnectionEvents;
import net.minecraft.server.MinecraftServer;

public class OpenToLan implements ClientModInitializer {
    public void onInitializeClient() {
        ClientPlayConnectionEvents.JOIN.register((handler, sender, client) -> {
            MinecraftServer world = client.getSingleplayerServer();
            if (world == null) return;
            world.execute(() -> {
                world.setUsesAuthentication(false);
                world.publishServer(MinecraftServer.MultiplayerScope.LAN, true, @port@);
            });
        });
    }
}
