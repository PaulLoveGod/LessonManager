# 레슨 매니저 (LessonManager)

프리랜서 강사가 레슨 일정, 회원·업체, 수입, 고객 예약·채팅을 관리하는 웹앱. 화면 문구와 코드 주석은 한국어이고, 고객용 공유 화면과 Remind 문구에는 중국어도 쓴다.

**별개 프로젝트:** 같은 컴퓨터의 `The_FIVE_Cloud`와는 관계없다. 그쪽 코드·Supabase 프로젝트·설정을 가져다 쓰거나 고치지 않는다.

## 구성

| 항목 | 값 |
| --- | --- |
| 저장소 | GitHub 공개 저장소 `PaulLoveGod/LessonManager` |
| 웹사이트 | https://paullovegod.github.io/LessonManager/ (GitHub Pages) |
| 백엔드 | Supabase 프로젝트 `lesson-manager`, ref `bmgeeyjuetgbrlxalzex`, 서울(ap-northeast-2) |
| 로그인 | Supabase Auth: Google(켜져 있음), 이메일+비밀번호, 이메일 링크/코드 |

- `index.html`: 앱 전체(CSS + 순수 JavaScript). 빌드, 패키지 설치, 자동 테스트가 없다. 외부 라이브러리는 CDN의 `supabase-js` 하나이며 버전이 고정돼 있다.
- `supabase/*.sql`: DB 스키마와 권한. **이미 적용됨.** 두 파일이 `lesson_manager_schema` 마이그레이션 하나로 적용돼 있으니 다시 실행하지 않는다.
- `README.md`: Supabase·Google Cloud 대시보드 설정 안내.
- `.nojekyll`: GitHub Pages가 파일을 그대로 내보내게 한다. 지우지 않는다.

## 실행 · 확인 · 배포

```bash
python3 -m http.server 8000      # http://localhost:8000 (Windows는 python 또는 py)

# index.html 안의 스크립트 문법 검사 (Node 필요)
node -e "const h=require('fs').readFileSync('index.html','utf8');for(const m of h.matchAll(/<script>([\s\S]*?)<\/script>/g))new Function(m[1]);console.log('ok')"
```

- **로컬에서 열어도 실제 운영 DB에 연결된다.** 테스트용 DB는 따로 없으므로, 로컬에서 저장·삭제·예약한 내용은 실제 데이터에 반영된다.
- Google 로그인과 메일 링크는 현재 페이지 주소로 돌아온다. localhost에서 쓰려면 Supabase의 Redirect URLs에 그 주소가 있어야 한다.
- **`main`에 푸시하면 곧바로 운영 사이트에 배포된다**(반영까지 잠시 걸림). 푸시 전에 문법 검사를 하고 브라우저로 확인한다.

## index.html 구조

`/* === */` 제목 주석으로 구역이 나뉜다. 줄 번호 대신 이름으로 검색한다.

- 화면: `PAGES.<이름> = function(el)`로 등록한다. 주소는 해시(`#calendar`, `#lessons` 등)이고 `route()` → `render()`가 그린다. 새 메뉴는 `MENU`에도 추가한다. `admin`, `system`은 관리자 전용.
- 공유 화면: `#share?u=<share_slug>&m=YYYY-MM`. 로그인 없이 열리며 `DB`를 쓰지 않고 rpc만 부른다.
- 공통 도구: `$`/`$$`(선택자), `esc`(HTML 이스케이프), `modal`/`confirmBox`/`toast`, `ic`(아이콘), `S()`(설정).
- 화면은 HTML 문자열로 만든다. 사용자·고객이 입력한 값은 반드시 `esc()`를 거친다.
- 날짜는 `YYYY-MM-DD`, 시간은 `HH:MM` 문자열. `ymd`, `parseYmd`, `toMin`, `fromMin`을 쓴다. 끝 시간이 시작보다 이르면 자정을 넘긴 레슨이다.
- 금액은 통화별로 따로 합산한다(`moneyMap`). 서로 다른 통화를 더하지 않는다.

### 데이터 저장

1. 로그인하면 `pullAll()`이 전체를 메모리의 `DB`로 읽고 `SNAP`에 사본을 둔다.
2. 화면 코드는 `DB`를 고친 뒤 `save()`를 부른다. 표에 직접 쓰지 않는다.
3. `push()`가 `SNAP`과 비교해 바뀐 행만 보낸다. **`DB` 배열에서 빠진 행은 클라우드에서도 삭제된다.** 일부만 불러온 목록으로 `DB`를 덮어쓰지 않는다.
4. 새 예약·채팅은 Realtime과 1분 간격 확인(`pullInbox`)으로 들어온다.

## 데이터베이스

모든 테이블·함수 이름은 `lm_`로 시작한다. 새로 만드는 것도 같다.

- `lm_lessons`, `lm_members`, `lm_companies`, `lm_places`, `lm_categories`, `lm_blocks`, `lm_bookings`: 기본 키 `(owner_id, id)`, 내용은 `data` jsonb. 항목만 늘릴 때는 대개 스키마 변경이 필요 없다. 앱 이름과 테이블의 연결은 `TABLES`에 있다.
- `lm_settings`: 사용자당 한 행(jsonb). 기본값은 `seed().settings`.
- `lm_profiles`: 권한(`관리자`/`회원`), 승인, 공유 주소. 처음 가입한 사람이 관리자가 된다.
- `lm_chat_messages`: 고객 채팅. `lm_admin_messages`: 관리자와 채팅.
- 상태값이 한국어 문자열(`예정`, `완료`, `취소`, `접수`, `완납` 등)이고 SQL 함수도 비교에 쓴다. 바꾸려면 양쪽과 기존 데이터를 함께 바꾼다.

보안:

- 모든 테이블에 RLS가 켜져 있고 본인 행만 접근한다. `anon`은 테이블 권한이 없다.
- 고객용 접근은 공개 함수 `lm_share_view`, `lm_share_book`, `lm_share_chat_send`, `lm_share_chat_fetch`뿐이다. `security definer`라 RLS를 우회하므로 입력 검사를 유지하고, 회원 이름·연락처 같은 정보를 반환하지 않게 한다.
- 새 테이블에는 RLS, 정책, `authenticated` 권한(grant)을 함께 넣는다.
- 저장소가 공개다. 코드에는 publishable 키만 둔다. `service_role`/secret 키, DB 비밀번호, Google 클라이언트 보안 비밀번호는 커밋하지 않는다.

스키마를 바꿀 때는 `supabase/003_설명.sql`처럼 새 번호 파일을 추가하고 같은 내용을 Supabase에 적용한다. 파일을 커밋하는 것만으로는 DB에 적용되지 않는다.
