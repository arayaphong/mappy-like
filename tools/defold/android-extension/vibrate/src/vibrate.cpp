// Native extension: makes an Android phone vibrate, which the Defold engine cannot do itself.
//   vibrate.start(milliseconds)
// The app's manifest needs the permission android.permission.VIBRATE.

#include <dmsdk/sdk.h>

#if defined(DM_PLATFORM_ANDROID)

#include <dmsdk/dlib/android.h>

// Java's Vibrator, as games use it: AudioAttributes.USAGE_GAME, so the phone's "touch feedback"
// setting does not silence it. Every reference is local and goes away with PopLocalFrame.
static bool Vibrate(JNIEnv* env, jobject activity, jlong ms)
{
    jclass activity_class = env->GetObjectClass(activity);
    jmethodID get_service = env->GetMethodID(activity_class, "getSystemService", "(Ljava/lang/String;)Ljava/lang/Object;");
    if (!get_service) return false;
    jobject vibrator = env->CallObjectMethod(activity, get_service, env->NewStringUTF("vibrator"));
    if (env->ExceptionCheck() || !vibrator) return false;
    jclass vibrator_class = env->FindClass("android/os/Vibrator");
    if (!vibrator_class) return false;

    if (android_get_device_api_level() < 26)
    {
        jmethodID vibrate = env->GetMethodID(vibrator_class, "vibrate", "(J)V");
        if (!vibrate) return false;
        env->CallVoidMethod(vibrator, vibrate, ms);
        return !env->ExceptionCheck();
    }

    jclass effect_class = env->FindClass("android/os/VibrationEffect");
    if (!effect_class) return false;
    jmethodID one_shot = env->GetStaticMethodID(effect_class, "createOneShot", "(JI)Landroid/os/VibrationEffect;");
    if (!one_shot) return false;
    const jint kDefaultAmplitude = -1;
    jobject effect = env->CallStaticObjectMethod(effect_class, one_shot, ms, kDefaultAmplitude);
    if (env->ExceptionCheck() || !effect) return false;

    jclass builder_class = env->FindClass("android/media/AudioAttributes$Builder");
    if (!builder_class) return false;
    jmethodID init = env->GetMethodID(builder_class, "<init>", "()V");
    jmethodID set_usage = init ? env->GetMethodID(builder_class, "setUsage", "(I)Landroid/media/AudioAttributes$Builder;") : 0;
    jmethodID build = set_usage ? env->GetMethodID(builder_class, "build", "()Landroid/media/AudioAttributes;") : 0;
    if (!build) return false;
    const jint kUsageGame = 14;
    jobject builder = env->NewObject(builder_class, init);
    if (env->ExceptionCheck() || !builder) return false;
    env->CallObjectMethod(builder, set_usage, kUsageGame);
    if (env->ExceptionCheck()) return false;
    jobject attributes = env->CallObjectMethod(builder, build);
    if (env->ExceptionCheck() || !attributes) return false;

    jmethodID vibrate = env->GetMethodID(vibrator_class, "vibrate", "(Landroid/os/VibrationEffect;Landroid/media/AudioAttributes;)V");
    if (!vibrate) return false;
    env->CallVoidMethod(vibrator, vibrate, effect, attributes);
    return !env->ExceptionCheck();
}

// A phone that cannot vibrate, or refuses, must not disturb the game: that is only logged.
static int Start(lua_State* L)
{
    DM_LUA_STACK_CHECK(L, 0);
    lua_Integer ms = luaL_checkinteger(L, 1);
    if (ms <= 0) return 0;
    dmAndroid::ThreadAttacher thread;
    JNIEnv* env = thread.GetEnv();
    if (!env || env->PushLocalFrame(24) != 0) return 0;
    bool ok = Vibrate(env, thread.GetActivity()->clazz, (jlong) ms);
    if (env->ExceptionCheck())
    {
        env->ExceptionDescribe();
        env->ExceptionClear();
    }
    env->PopLocalFrame(0);
    if (!ok) dmLogWarning("vibrate: the phone did not take it");
    return 0;
}

static const luaL_reg MODULE[] = { { "start", Start }, { 0, 0 } };

static dmExtension::Result Initialize(dmExtension::Params* params)
{
    lua_State* L = params->m_L;
    DM_LUA_STACK_CHECK(L, 0);
    luaL_register(L, "vibrate", MODULE);
    lua_pop(L, 1);
    return dmExtension::RESULT_OK;
}

#else

static dmExtension::Result Initialize(dmExtension::Params*)
{
    return dmExtension::RESULT_OK;
}

#endif

static dmExtension::Result Finalize(dmExtension::Params*)
{
    return dmExtension::RESULT_OK;
}

DM_DECLARE_EXTENSION(Vibrate, "Vibrate", 0, 0, Initialize, 0, 0, Finalize)
