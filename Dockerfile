FROM eclipse-temurin:17-jre-alpine@sha256:2b4113ae80e31f103b284dd3bc3e008add670cf8555417b5b289fa1128f2f0a3

LABEL org.opencontainers.image.title="QuickBite user-service - SS09 Exercise 04" \
      org.opencontainers.image.source="https://github.com/ng-trng-phcc/md05_ss09_bai_04" \
      org.opencontainers.image.description="Java 17 runtime consuming the same-pipeline GitLab build artifact"

WORKDIR /app

COPY --chown=10001:10001 build/libs/user-service.jar app.jar

USER 10001:10001
EXPOSE 8081

ENTRYPOINT ["java", "-jar", "app.jar"]
