# ── Stage 1: Build ──────────────────────────────
FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /app

# Copy pom.xml first so the dependency layer is cached until pom.xml changes
COPY pom.xml .
RUN mvn -B dependency:go-offline

COPY src ./src
RUN mvn -B clean package -DskipTests

# ── Stage 2: Run ────────────────────────────────
# JRE only (no compiler, no Maven) = smaller image, smaller attack surface
FROM eclipse-temurin:21-jre-alpine

# Run as an unprivileged user, never root
RUN addgroup -S -g 10001 app && adduser -S -u 10001 -G app app

WORKDIR /app

# Amazon RDS CA bundle, so the JDBC driver can verify the database's TLS certificate
# (sslmode=verify-full in the connection URL set by the ECS task definition).
ADD --chmod=644 https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem /app/certs/rds-global-bundle.pem

COPY --from=build --chown=app:app /app/target/*.jar app.jar

USER 10001
EXPOSE 8080

# Size the heap from the container's memory limit; crash fast (and get replaced) on OOM
ENV JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=75 -XX:+ExitOnOutOfMemoryError"

ENTRYPOINT ["java", "-jar", "app.jar"]
