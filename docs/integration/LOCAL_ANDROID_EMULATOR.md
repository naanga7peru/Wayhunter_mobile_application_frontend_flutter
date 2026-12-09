# Local Android emulator connection

The backend `Wayhunter.Api` development launch profile listens on `http://localhost:5055` on the Windows host. Android emulator loopback uses `10.0.2.2`, so launch the Flutter debug app from this repository with:

```powershell
flutter pub get
flutter run -d emulator-5554 --flavor staging --dart-define-from-file=dart-defines.local.json
```

The opt-in accepts HTTP only for the exact emulator host in a debug development build. Android's debug manifest permits cleartext only for that host. Staging and release still require HTTPS. Do not append `/api` to the base URL; each adapter supplies its verified route.

Check that the backend process is actually listening on port 5055 before launching:

```powershell
Get-NetTCPConnection -LocalPort 5055 -State Listen
```

If the backend uses another port, change the port in both the backend launch configuration and Flutter define. A physical Android device cannot use `10.0.2.2`; use a reachable, device-trusted HTTPS origin instead. This setup only establishes transport. Feature gates, credentials, provider configuration, and database state still determine each screen's actual behavior.
