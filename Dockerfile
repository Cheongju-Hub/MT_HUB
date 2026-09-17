# ── 빌드 스테이지 ─────────────────────────────
FROM eclipse-temurin:17-jdk AS build
WORKDIR /app

# 의존성 레이어 캐싱 — 소스 변경만으로는 이 레이어가 재실행되지 않음
COPY gradlew settings.gradle build.gradle ./
COPY gradle ./gradle
RUN chmod +x gradlew && ./gradlew --no-daemon dependencies || true

COPY src ./src
RUN ./gradlew --no-daemon clean bootJar -x test

# ── 실행 스테이지 ─────────────────────────────
FROM eclipse-temurin:17-jre
WORKDIR /app
COPY --from=build /app/build/libs/*.jar app.jar

# 업로드 파일 저장 경로 — 클라우드 플랫폼이 볼륨을 마운트해주지 않으면
# 컨테이너 재배포/재시작 시 사라짐 (로컬 디스크 스토리지의 한계, README 참고)
RUN mkdir -p /app/uploads/services
ENV FILE_UPLOAD_DIR=/app/uploads/services

EXPOSE 8080
ENTRYPOINT ["java", "-jar", "app.jar"]
