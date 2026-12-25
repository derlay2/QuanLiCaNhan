import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val releaseKeyPropertiesFile = rootProject.file("key.properties")
val releaseKeyProps = Properties().apply {
    if (releaseKeyPropertiesFile.exists()) {
        releaseKeyPropertiesFile.inputStream().use { load(it) }
    }
}

// Flutter chuyển các --dart-define sang Gradle dạng base64, cách nhau bằng dấu phẩy.
// NOTIFICATION_ACCESS=false tạo bản không khai báo dịch vụ đọc thông báo.
val notificationAccessDisabled = (project.findProperty("dart-defines") as String?)
    .orEmpty()
    .split(",")
    .filter { it.isNotBlank() }
    .map { String(Base64.getDecoder().decode(it)) }
    .contains("NOTIFICATION_ACCESS=false")

android {
    namespace = "com.example.quan_ly_ca_nhan"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.quan_ly_ca_nhan"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Khoá phát hành đọc từ android/key.properties (đã được git bỏ qua). Mẫu:
    //   storePassword=...
    //   keyPassword=...
    //   keyAlias=...
    //   storeFile=../upload-keystore.jks   (đường dẫn tính từ android/app)
    signingConfigs {
        create("release") {
            if (releaseKeyPropertiesFile.exists()) {
                keyAlias = releaseKeyProps.getProperty("keyAlias")
                keyPassword = releaseKeyProps.getProperty("keyPassword")
                storeFile = file(releaseKeyProps.getProperty("storeFile"))
                storePassword = releaseKeyProps.getProperty("storePassword")
            }
        }
    }

    if (notificationAccessDisabled) {
        sourceSets.getByName("release") {
            manifest.srcFile("src/noNotificationAccess/AndroidManifest.xml")
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            signingConfig = if (releaseKeyPropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                // Chưa có khoá phát hành: dùng khoá debug để `flutter run --release`
                // chạy được trên máy dev. Không dùng bản này để phát hành.
                logger.warn("android/key.properties chưa có: bản release đang ký bằng khoá debug.")
                signingConfigs.getByName("debug")
            }
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    testImplementation("junit:junit:4.13.2")
}

flutter {
    source = "../.."
}
