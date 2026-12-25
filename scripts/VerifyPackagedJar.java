import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.util.jar.JarFile;

/** Narrow application-resource audit, not a dependency vulnerability assessment. */
class VerifyPackagedJar {
    public static void main(String[] args) throws Exception {
        if (args.length != 1) throw new IllegalArgumentException("Expected executable JAR path");
        try (var jar = new JarFile(Path.of(args[0]).toFile())) {
            var entry = jar.getJarEntry("BOOT-INF/classes/application.yml");
            if (entry == null) throw new IllegalStateException("Missing application.yml");
            String config;
            try (var input = jar.getInputStream(entry)) {
                config = new String(input.readAllBytes(), StandardCharsets.UTF_8);
            }
            for (String required : new String[]{"${DB_USERNAME}", "${DB_PASSWORD}", "${JWT_SECRET_KEY}", "${SERVER_PORT:8081}"}) {
                if (!config.contains(required)) throw new IllegalStateException("Missing hardened configuration: " + required);
            }
            for (String forbidden : new String[]{"${DB_USERNAME:", "${DB_PASSWORD:", "${JWT_SECRET_KEY:", "DOCKER_PASSWORD", "dckr_pat_", "glpat-", "ghp_"}) {
                if (config.contains(forbidden)) throw new IllegalStateException("Unsafe application resource configuration");
            }
            var entries = jar.entries();
            while (entries.hasMoreElements()) {
                String name = entries.nextElement().getName();
                if (name.contains("/.env") || name.endsWith("/config.json") || name.endsWith(".pem") || name.endsWith(".key")) {
                    throw new IllegalStateException("Unexpected sensitive file in archive");
                }
            }
            String main = jar.getManifest().getMainAttributes().getValue("Start-Class");
            if (!"com.quickbite.user_service.UserServiceApplication".equals(main)) {
                throw new IllegalStateException("Unexpected executable application identity");
            }
        }
        System.out.println("Application JAR identity and mandatory external-secret configuration: PASS");
    }
}
