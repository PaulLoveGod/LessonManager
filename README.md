# 레슨 매니저 · 클라우드 버전

웹사이트 주소(GitHub Pages): https://paullovegod.github.io/LessonManager/

- 앱: `index.html` 한 파일 (화면 + Supabase 연결 코드). 코드에는 공개해도 되는 공개용(publishable) 키만 들어 있습니다.
- 백엔드: Supabase 프로젝트 `lesson-manager` (ref `bmgeeyjuetgbrlxalzex`, 지역 서울 ap-northeast-2). 테이블은 모두 `lm_`로 시작합니다.
- 스키마: `supabase/001_lesson_manager_schema.sql`, `supabase/002_lesson_manager_grants.sql` (이미 적용됨, 두 파일 내용을 한 번에 적용).

## 클라우드에 있는 것
- 사용자별 데이터: lm_lessons, lm_members, lm_companies, lm_places, lm_categories, lm_blocks, lm_bookings, lm_settings (행 단위 보안으로 본인 것만 읽고 씀)
- lm_profiles: 가입한 사람 목록(권한·승인·공유 링크 주소). 처음 가입한 계정이 관리자.
- lm_chat_messages: 공유 링크 고객 문의와 답장 / lm_admin_messages: 관리자와 채팅
- 공개 함수(로그인 없이 공유 링크에서만 사용): lm_share_view, lm_share_book, lm_share_chat_send, lm_share_chat_fetch
- 새 예약·새 채팅은 실시간으로 알림(+1분마다 확인)

## 사용자가 할 일 (Supabase 대시보드 · Google Cloud)
1. 앱 주소: 이 저장소의 GitHub Pages(https://paullovegod.github.io/LessonManager/)로 열립니다. Supabase는 HTML 페이지를 웹사이트로 보여 주지 않습니다(Storage·Edge Function 모두 일반 텍스트로 바꿈).
2. Supabase > Authentication > URL Configuration: Site URL을 `https://paullovegod.github.io/LessonManager/`로, Redirect URLs에 `https://paullovegod.github.io/LessonManager/**` 추가. (안 하면 메일 링크가 localhost로 열립니다.)
3. (선택) Authentication > Email Templates: ‘Magic Link’, ‘Confirm signup’, ‘Reset Password’ 메일 본문에 `{{ .Token }}` 을 넣으면 6자리 코드로도 로그인·확인할 수 있습니다.
4. (선택) 다른 강사도 가입시키려면 Authentication > SMTP에 메일 서버 연결. 기본 메일 서버는 이 Supabase 조직 구성원 주소로만, 시간당 몇 통만 보냅니다.
5. Google 로그인 (Continue with Google)
   - Google Cloud Console > Google 인증 플랫폼(OAuth 동의 화면): 외부(External) 앱 만들기, 앱 이름·지원 이메일 입력. 기본 범위(이메일·프로필)만 쓰면 ‘앱 게시’로 누구나 로그인 가능.
   - 클라이언트 > 클라이언트 만들기 > 웹 애플리케이션
     - 승인된 자바스크립트 원본: `https://paullovegod.github.io`
     - 승인된 리디렉션 URI: `https://bmgeeyjuetgbrlxalzex.supabase.co/auth/v1/callback`
   - Supabase > lesson-manager > Authentication > Sign In / Providers > Google: 켜고 클라이언트 ID·클라이언트 보안 비밀번호 입력 후 저장.
   - (선택) 구글 캘린더 보내기: Google Calendar API 사용 설정, 데이터 액세스(범위)에 `https://www.googleapis.com/auth/calendar.events` 추가. 이 범위는 Google 검수 전에는 테스트 사용자(대상 > 테스트 사용자에 본인 Gmail)만 쓸 수 있습니다.
