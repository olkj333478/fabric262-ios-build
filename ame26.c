#include <jni.h>
#include <stdint.h>
#define STB_IMAGE_RESIZE_IMPLEMENTATION
#include "stb_image_resize2.h"

// Preserve the 26.2 pixel layout enum, including alpha and channel ordering.
JNIEXPORT jlong JNICALL Java_org_lwjgl_stb_STBImageResize_nstbir_1resize_1uint8_1linear(
    JNIEnv *env, jclass type, jlong src, jint w, jint h, jint stride,
    jlong dst, jint outW, jint outH, jint outStride, jint layout) {
    return (jlong)(intptr_t)stbir_resize_uint8_linear(
        (const unsigned char *)(intptr_t)src, w, h, stride,
        (unsigned char *)(intptr_t)dst, outW, outH, outStride, (stbir_pixel_layout)layout);
}

// LWJGL 3.3.3 lacks the JNI overload for (ALCsizei, ALCenum*, ALCboolean).
typedef char (*EventControl)(int, const int *, char);
JNIEXPORT jboolean JNICALL Java_org_lwjgl_openal_SOFTSystemEvents_setEvents(
    JNIEnv *env, jclass type, jlong address, jintArray events, jboolean enable) {
    if (!address || !events) return JNI_FALSE;
    jsize count = (*env)->GetArrayLength(env, events);
    jint *values = (*env)->GetIntArrayElements(env, events, NULL);
    if (!values) return JNI_FALSE;
    char result = ((EventControl)(intptr_t)address)(count, values, (char)enable);
    (*env)->ReleaseIntArrayElements(env, events, values, JNI_ABORT);
    return result ? JNI_TRUE : JNI_FALSE;
}
