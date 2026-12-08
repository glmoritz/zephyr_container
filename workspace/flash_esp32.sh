# Flash the active project. Delegates to the helper, which knows whether the
# project is a plain image at 0x0 or MCUboot + a signed app (sysbuild.conf).
bash /workspace/scripts/zephyr-project.sh flash "${1:-/dev/ttyACM0}"
