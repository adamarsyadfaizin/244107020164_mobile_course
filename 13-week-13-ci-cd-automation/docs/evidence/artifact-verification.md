## Run #29 (48760095049) - sebelum perbaikan manifest

### build-info.txt dari artefak (ditulis runner)
    commit: 8f08374037573b30b81ff5238bb542386ee6908e
    ref: refs/pull/29/merge
    run: https://github.com/adamarsyadfaizin/244107020164_mobile_course/actions/runs/48760095049 (attempt 1)
    pubspec version: 1.1.0+2
    flutter 3.47.1
    
    aa82b0e73e53170186ac9d8a611f01376631a6d9c30e7ccf231ffd1212ac2f8c  build/app/outputs/flutter-apk/app-release.apk
    386df2b380986dde30f1775483292fef92c454e7a7c6ab9f1e83b5c1d7df9c8c  build/app/outputs/bundle/release/app-release.aab
    
    -rw-r--r-- 1 runner runner 52849691 Dec 11 10:11 build/app/outputs/bundle/release/app-release.aab
    -rw-r--r-- 1 runner runner 54263717 Dec 11 10:10 build/app/outputs/flutter-apk/app-release.apk

### Verifikasi ulang di laptop setelah artefak diunduh
    $ sha256sum app-release.apk app-release.aab
    aa82b0e73e53170186ac9d8a611f01376631a6d9c30e7ccf231ffd1212ac2f8c *app/outputs/flutter-apk/app-release.apk
    386df2b380986dde30f1775483292fef92c454e7a7c6ab9f1e83b5c1d7df9c8c *app/outputs/bundle/release/app-release.aab
    $ aapt2 dump badging app-release.apk | grep ^package
    package: name='com.example.week5_offline_notes' versionCode='2' versionName='1.1.0' platformBuildVersionName='16' platformBuildVersionCode='36' compileSdkVersion='36' compileSdkVersionCodename='16'
    $ aapt2 dump permissions app-release.apk
    package: com.example.week5_offline_notes
    permission: com.example.week5_offline_notes.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION
    uses-permission: name='com.example.week5_offline_notes.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'
    $ apksigner verify --print-certs app-release.apk
    Signer #1 certificate DN: C=US, O=Android, CN=Android Debug
    Signer #1 certificate SHA-256 digest: 48d8271cce12a7827d745a8f135f28df7c8f0ffb801026d03ecbd2eed7d336bb

## Run #33 (48765772515) - setelah perbaikan manifest

### build-info.txt dari artefak (ditulis runner)
    commit: acc9a3ec8e82824abfffc119d1c24361c0a792bb
    ref: refs/pull/29/merge
    run: https://github.com/adamarsyadfaizin/244107020164_mobile_course/actions/runs/48765772515 (attempt 1)
    pubspec version: 1.1.0+2
    flutter 3.47.1
    
    f3ffb283dd2551f4f7d6d3c1a559494ded0caf24d4bafeba96522a4d4dbf400c  build/app/outputs/flutter-apk/app-release.apk
    c96b075f872e6fa9364a95d6b25a691b3c0ce149d4788e94b722f6cc1ea850f1  build/app/outputs/bundle/release/app-release.aab
    
    -rw-r--r-- 1 runner runner 52849734 Dec 11 10:45 build/app/outputs/bundle/release/app-release.aab
    -rw-r--r-- 1 runner runner 54263741 Dec 11 10:45 build/app/outputs/flutter-apk/app-release.apk
    
    package: name='com.example.week5_offline_notes' versionCode='2' versionName='1.1.0' platformBuildVersionName='16' platformBuildVersionCode='36' compileSdkVersion='36' compileSdkVersionCodename='16'
    package: com.example.week5_offline_notes
    uses-permission: name='android.permission.INTERNET'
    permission: com.example.week5_offline_notes.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION
    uses-permission: name='com.example.week5_offline_notes.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'

### Verifikasi ulang di laptop setelah artefak diunduh
    $ sha256sum app-release.apk app-release.aab
    f3ffb283dd2551f4f7d6d3c1a559494ded0caf24d4bafeba96522a4d4dbf400c *app/outputs/flutter-apk/app-release.apk
    c96b075f872e6fa9364a95d6b25a691b3c0ce149d4788e94b722f6cc1ea850f1 *app/outputs/bundle/release/app-release.aab
    $ aapt2 dump badging app-release.apk | grep ^package
    package: name='com.example.week5_offline_notes' versionCode='2' versionName='1.1.0' platformBuildVersionName='16' platformBuildVersionCode='36' compileSdkVersion='36' compileSdkVersionCodename='16'
    $ aapt2 dump permissions app-release.apk
    package: com.example.week5_offline_notes
    uses-permission: name='android.permission.INTERNET'
    permission: com.example.week5_offline_notes.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION
    uses-permission: name='com.example.week5_offline_notes.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'
    $ apksigner verify --print-certs app-release.apk
    Signer #1 certificate DN: C=US, O=Android, CN=Android Debug
    Signer #1 certificate SHA-256 digest: 2e108549de64c3849cbd3c89cfc1251b9d0300386e8c10e644e04a5791e1466b

