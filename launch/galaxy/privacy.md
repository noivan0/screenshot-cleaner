# 개인정보 문안 (갤럭시 스토어 제출용)

## 데이터 수집: 없음 (Data Not Collected)

Sievly는 어떤 개인정보도 수집·전송·공유하지 않습니다.

- 계정이 없고 서버가 없습니다. 광고·분석·추적 SDK가 없습니다.
- 앱에 인터넷 권한이 없습니다. 사진과 사진 속 글자(OCR 결과)는 기기 밖으로
  나갈 수 없습니다. 문자 인식은 번들된 ML Kit 모델로 기기 안에서만 이뤄집니다.
- OCR 색인과 사용량 카운터는 앱 전용 저장소에 저장되며 백업에서 제외됩니다.
- 보관함 사진은 AES-256-GCM으로 암호화되고, 키는 AndroidKeyStore에 보관됩니다.
  백업·기기 이전에서 제외됩니다.

## 권한 사유

- 사진 접근(READ_MEDIA_IMAGES): 스크린샷 표시·검색·정리. 사용자가 확인하고
  확정하기 전에는 아무것도 삭제되지 않으며, 삭제는 시스템 휴지통(30일 보관)을
  거칩니다.
- 생체인증(USE_BIOMETRIC): 보관함 열람 시 본인 확인. 생체 정보는 기기 밖으로
  나가지 않으며 앱이 접근할 수 없습니다.

## English summary

Sievly collects no data. No account, no server, no ads, no tracking. The app
has no internet permission; photos and OCR text never leave the device. Vault
photos are encrypted with AES-256-GCM with keys in AndroidKeyStore and are
excluded from backup and device transfer.
