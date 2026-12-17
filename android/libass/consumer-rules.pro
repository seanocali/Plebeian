# JNI exports bind by name (Java_io_github_seanocali_plebeian_libass_*); keep the names stable.
-keepclasseswithmembernames class io.github.seanocali.plebeian.libass.* {
    native <methods>;
}
