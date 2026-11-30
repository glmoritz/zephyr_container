# libfixmath as a Zephyr module. Options come from Kconfig (menuconfig ->
# "libfixmath"); they are applied as the library's FIXMATH_* defines on
# every user of the header too, so the inline functions agree.

if(CONFIG_LIBFIXMATH)
  set(LFM ${CMAKE_CURRENT_LIST_DIR}/libfixmath)

  # Named, so projects can inspect it ($<TARGET_FILE:libfixmath>).
  zephyr_library_named(libfixmath)
  zephyr_library_sources(${LFM}/fix16.c ${LFM}/uint32.c)
  zephyr_library_sources_ifdef(CONFIG_LIBFIXMATH_STR  ${LFM}/fix16_str.c)
  zephyr_library_sources_ifdef(CONFIG_LIBFIXMATH_SQRT ${LFM}/fix16_sqrt.c)
  zephyr_library_sources_ifdef(CONFIG_LIBFIXMATH_EXP  ${LFM}/fix16_exp.c)
  zephyr_library_sources_ifdef(CONFIG_LIBFIXMATH_TRIG ${LFM}/fix16_trig.c)
  # System include: vendored code, so its header does not trip our
  # -Wconversion / -Wsign-conversion checks.
  zephyr_system_include_directories(${LFM})

  # Upstream code: not ours to restyle, silence what it trips.
  zephyr_library_compile_options(-Wno-sign-compare -Wno-unused-function)

  if(NOT CONFIG_LIBFIXMATH_ROUNDING)
    zephyr_compile_definitions(FIXMATH_NO_ROUNDING)
  endif()
  if(NOT CONFIG_LIBFIXMATH_OVERFLOW_CHECK)
    zephyr_compile_definitions(FIXMATH_NO_OVERFLOW)
  endif()
  if(NOT CONFIG_LIBFIXMATH_64BIT)
    zephyr_compile_definitions(FIXMATH_NO_64BIT)
  endif()
  if(NOT CONFIG_LIBFIXMATH_HARD_DIVISION)
    zephyr_compile_definitions(FIXMATH_NO_HARD_DIVISION)
  endif()
  if(NOT CONFIG_LIBFIXMATH_CACHE)
    zephyr_compile_definitions(FIXMATH_NO_CACHE)
  endif()
  if(CONFIG_LIBFIXMATH_SIN_LUT)
    zephyr_compile_definitions(FIXMATH_SIN_LUT)
  endif()
  if(CONFIG_LIBFIXMATH_FAST_SIN)
    zephyr_compile_definitions(FIXMATH_FAST_SIN)
  endif()
endif()
