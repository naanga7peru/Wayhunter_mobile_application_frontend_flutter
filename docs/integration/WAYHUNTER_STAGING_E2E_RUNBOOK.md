# Wayhunter Android staging E2E runbook

**Step 84E · Backend review handover ready locally · Offline preparation accepted · Live execution ON HOLD.**

Indha runbook future staging test-ku. Written approval varra varaikkum device-la app launch, health probe, Sign In, OTP delivery/verify, backend/provider request, fixture change, SQL/DDL or migration edhuvum run panna koodadhu. Maps config, signing, production release ellam indha pass scope-ku veliya.

## 1. First live test-ku mandatory gate

- [ ] **Approval** — Team/QA approval record-la staging environment, run window, exact route + method allowlist, named tester and disposable A/B account aliases confirm pannunga. Login session creation, OTP verify/resend, and logout revocation-ku operation-by-operation permission venum. Health, negative cases, fault scenarios and provider/asset traffic include panna avatraiyum explicit-a approve pannanum. Vera backend write-ku separate approval.
- [ ] **Deployment** — Backend owner approved non-production HTTPS origin and **full deployed backend commit SHA**-vai deployment record-lendhu supply pannanum. UTC deployment time and build/artifact reference record pannunga. Multiple replicas same revision serve panradha owner confirm pannanum. Origin/deployed SHA change aana approval and contract check repeat pannunga. Local backend SHA and `GET /health` result deployment SHA evidence-a use pannaadheenga.
- [ ] **Contract and runtime** — Deployed SHA-la approved methods, status codes, effective flags and automatic app requests match aagudha review pannunga. Owner confirmation-la identity SQL, JWT/session validation/revocation, each selected module SQL schema readiness, runtime bindings and fixture readiness include pannunga. Approved OTP-ku disposable inbox and authorized staging mail delivery venum. Provider-dependent row-ku provider binding, allowed hosts and quota approval venum. QA indha runbook-la SQL, migrations or provider configuration execute panna koodadhu.
- [ ] **Accounts** — Backend owner already provision panna distinct A/B disposable accounts, test-only inboxes and pre-existing fixtures use pannunga. Basic Sign In/reads-ku active verified accounts venum. OTP case-ku approved pending verification state, plus activation side effects (eligible welcome Coins, for example) reviewed-a irukkanum. Same fixture state repeatable illa na OTP case BLOCKED. Credentials, OTP and fixture lookup values approved secure channel-la mattum.
- [ ] **Android** — Authorized physical Android device and platform-tools ready-a irukkanum. HTTPS hostname certificate SAN-oda match, certificate chain Android trust store-la trusted, staging DNS/device reachability owner confirm pannirukkanum. TLS bypass, custom local trust define and cross-origin redirects use pannaadheenga. Device serial local-la vechukkonga. Build inputs-ku preflight pass and reviewed staging debug APK evidence venum.
- [ ] **Launch and navigation allowlist** — App launch-ku munnaadi existing staging installation-la saved session irukka scope confirm pannunga. Saved session irundha tester tap pannuradhukku munnaadi owner validation, Home profile/banner reads, asset loads and banner refresh start aagalaam. Fresh install with empty credential storage-la Sign In screen-ku app HTTP call illa. Each selected screen-oda automatic requests-um approval-la include pannunga. Asset traffic scope-la illaina pre-existing image-free fixtures venum. [Exact request inventory](WAYHUNTER_STAGING_TEST_MATRIX.md#step-84d--automatic-request-inventory)

### Backend approval-ku submit panna vendiya allowlist

| Planned step | Exact minimum scope |
| --- | --- |
| Launch with saved session, force-stop/reopen or Home entry | Bearer `GET /api/mobile/identity/me` and `GET /api/mobile/advertisements/active?placement=HomeBanner`. Restore validation and Home profile rendum same path-ai thani call-a use pannum. Home banner refresh repeats the approved GET. |
| Fresh Sign In | Above Home GETs plus user-initiated `POST /api/mobile/identity/login`. Successful login directly opens Home. Restore-only owner validation is a separate client path. |
| OTP cases | User-initiated `POST /api/mobile/identity/verify-otp` and/or `POST /api/mobile/identity/resend-otp`. Approve exact case, entry point, disposable inbox, activation/reward or failed-attempt effects and resend delivery. |
| Sign Out | User-initiated Bearer `POST /api/mobile/auth/logout` while a local token exists. Approve revocation of the current test session. |
| Profile or module tests | Approve exact matrix IDs, route/query variants and navigation path. Profile reuses `GET /api/mobile/identity/me`. Hunter landing itself loads `GET /api/mobile/hunter/places`. Traveller and Game landing pages show menus and their child screens load data. |
| Provider, assets or liveness | Approve each selected provider-backed app route, any backend egress/quota, exact asset hosts and redirect policy, and SDK/browser traffic if used. `GET /health` is operator-initiated and requires explicit scope. |

Initial staging pass-la Route Review, provider screens and ad/sponsor links exclude pannunga. Route Review screen open panninaale eligible stops and current session irundha Bearer `POST /api/mobile/trip-plans/routes/preview` send aagum. Idhu compute and provider-quota operation. `WAYHUNTER_ENABLE_TRIP_SESSION_DISCOVERY` omit pannunga. Known-session recovery and current-session discovery separate calls. Preflight discovery flag enabled list-la irundha reject pannum. [Route Review](../../lib/features/traveller/planning/presentation/trip_route_review.dart) · Preflight source `tool/android_staging_preflight.ps1` · [Host inventory](WAYHUNTER_STAGING_TEST_MATRIX.md#provider-and-asset-host-inventory)

### Home banner polling control

- **Initial request** — Baseline Home mount-la banner panel `GET /api/mobile/advertisements/active?placement=HomeBanner` automatic-a send pannum. Initial success appuram `HomeBanner` mount aagum. Empty success-um banner widget mount pannum. Initial error-la retry user action. Home remount can start another initial read. Same session and placement-ku in-flight read irundha adapter adhai reuse pannum.
- **Recurring request** — Same Bearer GET every **15 seconds** after timer start while Home's route is current and app lifecycle is `resumed`. In-flight refresh irundha tick skip aagum. 3-second card rotation local UI operation. Rotation may render a new image and cause an asset GET. Refresh failure last successful data-ai retain pannum.
- **Verified stop** — Profile tab select pannina Home unmount aagi `dispose` timers cancel pannum. Notifications maadhiri current route-ai cover pannina pause aagum. App background/non-resumed state-um timer cancel pannum. Current/resumed thirumba aana fresh interval restart aagum. Source and existing mock tests cover Profile tab during in-flight read, no new poll while away, route cover, pause/resume timing and late result discard after Sign Out/account switch.
- **During an approved run** — Banner observation mudinja udane Profile tab-ku move pannunga if Profile's `GET /api/mobile/identity/me` and any avatar asset are in scope. Illaina app-ai background-la vechukkonga. Indha controls future poll ticks-ai stop pannum. Already dispatched HTTP request complete aagalaam. Home-ku return pannina initial read and polling restart aagalaam. Sign Out protected shell-ai remove pannum, aana session revocation POST separate approval venum. Poll stop-ku Sign Out tap panna thevai illa.

[Banner lifecycle](../../lib/features/advertisements/presentation/home_banner.dart) · [Ad request reuse](../../lib/features/advertisements/data/home_advertisements_api.dart) · [Widget lifecycle tests](../../test/advertisements/home_banner_lifecycle_test.dart) · [Home integration tests](../../test/person1/home_profile_ads_test.dart)

## 2. Offline preflight and gated build

Repo root-la offline test suite run pannalaam. Existing suite synthetic origins mattum use pannum.

```powershell
.\test\tool\android_staging_preflight.tests.ps1
```

Team approved origin supply pannina piragu, independently approved value-ai `WAYHUNTER_APPROVED_STAGING_ORIGIN`-la set pannunga. Intended build origin-ai `WAYHUNTER_API_BASE_URL`-la set pannunga. Rendum HTTPS origin mattum. Path (`/api` உட்பட), query, fragment, user info and loopback allowed illa. Preflight supplied values compare pannum. Real host/DNS/TLS, deployed SHA or approval record validity operator confirm pannanum.

```powershell
.\tool\android_staging_preflight.ps1 `
  -AndroidFlavor staging `
  -WayhunterEnvironment staging `
  -BuildOrigin $env:WAYHUNTER_API_BASE_URL `
  -ApprovedStagingOrigin $env:WAYHUNTER_APPROVED_STAGING_ORIGIN `
  -EnabledApprovalDependentFlags @()
```

Expected success line `Staging preflight passed: flavor, environment, HTTPS origin, disabled approval flags, and package ID verified.` Failure exit code 1. Pass line and UTC record pannunga. Script-ku pass pannina list and actual build defines rendu match-a manual-a review pannunga. Script Gradle source and explicit inputs mattum check pannum. App/Gradle/network start pannaadhu.

Indha seven defines-um staging baseline-la omit pannunga. `WAYHUNTER_ENABLE_TRIP_SESSION_DISCOVERY`, `WAYHUNTER_ENABLE_LIVE_AI_TRIP_GENERATION`, `WAYHUNTER_ENABLE_HOME_DASHBOARD_READS`, `WAYHUNTER_ENABLE_LIVE_HUNTER_DRAFT_MUTATIONS`, `WAYHUNTER_ENABLE_LIVE_GAME_DRAFT_MUTATIONS`, `WAYHUNTER_ENABLE_LIVE_GAME_ATTEMPT_WRITES`, `WAYHUNTER_ENABLE_LIVE_VOUCHER_REDEMPTION`. Extra `--dart-define-from-file`, Maps/Mapbox and local certificate overrides use pannaadheenga. Preflight source `tool/android_staging_preflight.ps1` · Offline tests `test/tool/android_staging_preflight.tests.ps1` · [App config](../../lib/app/bootstrap/bootstrap.dart)

Approved execution window-la, successful preflight-ku appuram same reviewed origin-oda build command. Existing local Flutter/Android toolchain and dependencies ready-a irukkanum. Step 84C-la build run panna thevai illa.

```powershell
flutter build apk --debug --flavor staging --target lib/main.dart --no-pub `
  --dart-define=WAYHUNTER_ENV=staging `
  "--dart-define=WAYHUNTER_API_BASE_URL=$env:WAYHUNTER_API_BASE_URL"
if ($LASTEXITCODE -ne 0) { throw 'Staging debug APK build failed.' }
Get-FileHash -Algorithm SHA256 -LiteralPath 'build/app/outputs/flutter-apk/app-staging-debug.apk'
```

Expected package `lk.wayhunter.wayhunter_mobile.staging`, artifact `build/app/outputs/flutter-apk/app-staging-debug.apk`. APK package-ai Android SDK APK Analyzer-la check panni, build input revision, dirty workspace snapshot reference and APK SHA-256 record pannunga. Launch-ku munnaadi package and hash match venum. Live approval gate complete aana piragu mattum selected device-la `adb -s <device-serial> install -r build/app/outputs/flutter-apk/app-staging-debug.apk`. Success confirm pannitu launch pannunga. Expected activity component `lk.wayhunter.wayhunter_mobile.staging/lk.wayhunter.wayhunter_mobile.MainActivity`. If `GET /health` separately allowed, HTTP 200 with service `Wayhunter.Api` and status `ok` check pannunga. Adhu liveness mattum. Device TLS, SQL, providers and deployed SHA-ku separate evidence venum. [Gradle](../../android/app/build.gradle.kts) · [Flutter entry point](../../lib/main.dart) · Health controller (local sibling path `../../../Wayhunter_Backend_Merged_Develop_E2E/src/Wayhunter.Api/Controllers/HealthController.cs`)

## 3. Approved window-la mattum execution order

1. **A Sign In.** Secure channel-lendhu A credential-ai app-la direct-a enter pannunga. Login response session credential and expiry validate panni app secure storage-la save pannum. App appuram Home-ai directly open pannum. Baseline Home-oda `GET /api/mobile/identity/me` profile response session owner-oda match aaganum. AuthGate-oda separate owner revalidation restore-la nadakkum. OTP screen registration flow-lendhu varudhu. Pre-provisioned pending OTP-ku separately authorized entry/harness confirm aagala na OTP UI case-ai BLOCKED-nu mark pannunga. Register or password recovery button use panna separate permission venum. [Auth flow](../../lib/features/auth/presentation/auth_flow.dart) · [Auth gate](../../lib/features/auth/presentation/auth_gate.dart) · [Profile adapter](../../lib/features/profile/data/my_profile_api.dart)
2. **Approved OTP scenario.** Matrix-la approved verify/resend actions mattum. Verify 204 app-ai Sign In-ku return pannum. Invalid/expired 400, resend 202, approved cooldown fixture 429 and delivery unavailable 503-la UI feedback check pannunga. Invalid OTP attempt may update its failed-attempt counter, so andha negative case-um explicit-a approve pannanum. Numeric `Retry-After` irundha app adhai use pannum. Illaina app cooldown use pannum. Resend 202-ku delivery confirm panna disposable inbox observation venum. Mail/code values evidence-la capture pannaadheenga. Timeout or uncertain verify/resend outcome vandha stop panni operator kitta reconcile pannunga.
3. **Session restore.** A sign-in success appuram app force-stop panni same installation reopen pannunga. Saved session owner and server `/me` match aana Home open aaganum. Approved expired/current-session 401 case-la signed-out/expired state. Auth gate `/me` 403 session-ai clear pannum. Signed-in resource 403-la access denied, active shell retain aaganum. Wrong owner restore, old response showing after switch or token/storage failure vandha stop. [Auth gate](../../lib/features/auth/presentation/auth_gate.dart) · [Session API](../../lib/core/network/session_api.dart)
4. **A reads, logout, B reads.** A-oda approved GET cases observe pannunga. Logout backend revocation explicit-a approved irundha mattum Sign Out tap pannunga. Token irundha client `POST /api/mobile/auth/logout` attempt pannitu `finally`-la local session clear pannum. Token illaina local clear mattum. Backend reference contract revocation success-ku 204. Network/API failure-a app local sign-out with unconfirmed revocation-nu kaattum if local clear succeeds. Storage clear failure-la local cleanup retry kidaikkum. Current-session 401, restore denial or owner mismatch local clear path-ai use pannum. Local clear and server revocation results separate-a record pannunga. Unconfirmed revocation/storage cleanup-na B switch-ai pause pannunga. B Sign In panni A/B owner markers compare pannunga. A-oda private fixture B list, detail, stale screen or reopened app-la expose aaga koodadhu. Approved fixture IDs mattum use pannunga. UI-la safe detail entry illaina approved staging harness venum. Rendum illaina case BLOCKED. Raw tokens export/replay pannaadheenga. Shared approved content rendu accounts-kum visible-a irukkalaam. [Auth flow](../../lib/features/auth/presentation/auth_flow.dart) · [Session controller](../../lib/core/auth/session_controller.dart) · Reference logout controller (local sibling path `../../../Wayhunter_Backend_Merged_Develop_E2E/src/Wayhunter.Api/Controllers/Mobile/IdentitySocial/SessionLogoutController.cs`)
5. **Network failure and retry.** Approved fault case-la selected GET-ku device network disconnect/reconnect or approved fixture harness use pannunga. Shared HTTP timeout default 15 seconds, redirects disabled. Timeout/TLS/network loss-la HTTP status illainu record pannunga. Error/empty distinction, UI retry if exposed, and authorized GET reconnect effect verify pannunga. Home banner refresh last good result-ai kaattalaam. Same-session cached UI-ai new 200-nu count pannaadheenga. Login, OTP and logout timeout-la automatic/manual replay pannaama operator outcome confirm pannunga. Missing runtime/vendor access-ku config change pannaama BLOCKED. [API client](../../lib/core/network/api_client.dart) · [HTTP transport](../../lib/core/network/package_http_transport.dart)

## 4. Evidence and stop conditions

| Record | Safe value |
| --- | --- |
| Run context | Approval reference, UTC, frontend branch/full HEAD and reviewed workspace reference, deployed backend SHA + deployment record, device model/Android version, package/APK hash, preflight pass |
| Per check | Matrix case ID, A/B alias, method and route template, fixture alias, expected/actual HTTP category or no HTTP response, UI outcome, PASS/FAIL/BLOCKED and reason |
| Troubleshooting | Redacted correlation ID if approved, route/verb trace summary and retry outcome. Approved staging observability metadata mattum. |

Credentials, OTP, inbox details, bearer headers/tokens, raw payloads, user/fixture IDs, URLs with keys, GPS/contacts, voucher code/QR and PII evidence-la omit pannunga. Approved redaction verify panna mudiyalaina text-only observation use pannunga. Screenshots/logs collect panna permission irukkanum. Voucher screen-ku text-only status evidence podhum.

**Immediately stop** on unapproved method, provider/notification call or fixture mutation, A/B crossover, unexpected account/Coins changes, unexpected OTP delivery, origin/SHA/package/flag mismatch, TLS or redirect failure, or exposed secret. App-ai close/disconnect, sanitized evidence record panni owner-ku approved channel-la report pannunga. Scope and deployment reconfirm aana piragu thaan resume. Expected 403/404 case-la scope and fixture correct-a irundha matrix criteria use pannunga.

## 5. Evidence sources

- `SOURCE` — Active owner rules and draft Master BRD v2.1. Archive retention, route-scoped hazard, Coins and voucher rules-ku active rules precedence. [Active rules](../second-brain/ACTIVE_RULES.md) · [Context](../second-brain/CONTEXT.md) · Draft Master BRD (local sibling path `../../../Wayhunter_SecondBrain_Docs/01_Wayhunter_Master_BRD_v2.1.pdf`)
- `CODE_VERIFIED` — Local Flutter working tree on `task/mobile-auth-ui-polish` at HEAD `7b2a705cce2a4883220cd09a1d56b3bf1c4ab074`. Local backend reference `Wayhunter_Backend_Merged_Develop_E2E` at `c8b3aa60eed28da4d7a78039ca1e4a5607c3921c`. Step 84A-nu label panna standalone report local-la kidaikkala. Available integration findings and current source compare pannappattadhu. [Batch 5](MOBILE_ANDROID_E2E_BATCH_5.md) · [Batch 4](MOBILE_BACKEND_INTEGRATION_BATCH_4.md)
- `PROPOSED` — Matrix fixtures and future execution order. `DECISION_REQUIRED` — Deployment, precise live allowlist, OTP entry and side effects, logout revocation, safe fixture/harness access, provider/asset traffic and fault cases team confirmation pending.

## 6. Manual Git handover

**Team member manual-a mattum execute pannanum.** Step 84E local branch `task/mobile-auth-ui-polish`, observed base HEAD `7b2a705cce2a4883220cd09a1d56b3bf1c4ab074`, staged list empty. Indha HEAD workspace changes-ai include pannaadhu. All four paths below were untracked at audit time. Other modified/untracked app code, Gradle, dependencies and widget tests have separate changes. [Module owners](../OWNERSHIP_MAP.md)

| Backend review file | Role |
| --- | --- |
| `docs/integration/WAYHUNTER_STAGING_E2E_RUNBOOK.md` | Stage in docs review commit |
| `docs/integration/WAYHUNTER_STAGING_TEST_MATRIX.md` | Stage in docs review commit |
| `tool/android_staging_preflight.ps1` | Include as existing preflight tooling in the handover. Team can review the tool pair in a separate commit or include it with the docs by explicit choice. |
| `test/tool/android_staging_preflight.tests.ps1` | Include with the preflight script so the reviewer can reproduce the synthetic checks |

1. **Check branch and index.** Run `git branch --show-current`, `git status --short --branch --untracked-files=all` and `git diff --cached --name-only`. If any unrelated files are staged, leave their index as-is and coordinate before committing. Confirm team-approved PR base and destination branch. Review the exact listed paths and check secret-free content.
2. **Stage explicit paths only.** Team manually selects the two doc paths. Include both tooling paths only for the reviewed four-file package or in a separate tool-pair commit. Review `git diff --cached --name-status`, `git diff --cached --check` and `git diff --cached`. Staged file list must match the intended package exactly. Leave the rest of this workspace's changes out.
3. **Record evidence limits and commit.** Docs can be isolated and committed. Current base HEAD's `android/app/build.gradle.kts` has no staging flavor, so the docs or four-file package alone cannot reproduce this workspace's 29-check pass on a clean checkout. Current banner and lifecycle evidence also includes working-tree changes. Link the separately reviewed Flutter/Gradle implementation SHA and run preflight against that approved snapshot before claiming clean-checkout reproduction. Use the handover table to link both tool files at a pushed SHA that contains them. Local-only evidence paths are listed as paths. Keep source, signing and Maps changes in their own review. Commit manually after review of staged diff, then read the full SHA with `git rev-parse HEAD` and confirm each path with `git ls-tree -r --name-only <full-commit-sha> -- <repo-relative-path>`.
4. **Push and open PR manually.** Push only the approved review branch to the team-confirmed GitHub repo. After push, check GitHub branch points to the expected SHA and each file exists at that SHA. Open PR against team-approved base. In PR include BRD/Auth, Admin and module scope, reviewed source revision, actual changed files, 29-check working-tree result, remaining approvals and risk that docs-only tip is not the executable staging source. No direct main push.
5. **Share immutable links after push verification.** Use confirmed GitHub repo root and confirmed full SHA. Commit link format `<repo-root>/commit/<full-commit-sha>`. File permalink format `<repo-root>/blob/<full-commit-sha>/<repo-relative-path>`. Use forward-slash paths from the table, verify all four at the corresponding pushed commit(s), and share links plus full SHA(s) and PR link with Backend Team. If docs and tools have separate commits, share the matching SHA for each or use a confirmed common tip containing all four. Share frontend implementation SHA separately if it differs. Backend deployment SHA is a separate owner-supplied record.
