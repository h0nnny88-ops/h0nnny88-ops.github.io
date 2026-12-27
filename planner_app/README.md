# 플래너

할 일 · 시간표 · 집중 타이머 · 리뷰 앱 (Flutter, Android)

- **목표**: 일일/주간/월간/장기 단위로 할 일을 만들고 단위별 투자시간 목표를 정한다.
- **타이머**: 시작하면 방해금지가 켜지고, 목표 시간이 되면 알람 + 자동 완료.
- **리뷰**: 카테고리별 달성률, 투자시간, 실패 이유, 주간/월간 추이.

## 구조

| 파일 | 역할 |
| --- | --- |
| `lib/models.dart` | 데이터 모델 |
| `lib/store.dart` | 상태, 저장, 주기/달성률 계산, 타이머, 알림 예약 |
| `lib/ui/` | 화면 |
| `android/.../Planner.kt` | 알람, 방해금지, 재부팅 후 복구 |

데이터는 기기 안에만 저장된다.

## 빌드

```
flutter test
flutter build apk --release --target-platform android-arm,android-arm64
cd android && ./gradlew :app:testDebugUnitTest   # 알람/방해금지 테스트
```

릴리스 서명에는 `android/key.properties`와 `android/release.jks`가 필요하다(커밋 금지).
없으면 디버그 키로 서명되며, 서명이 다른 APK로는 기존 앱을 업데이트할 수 없다.
