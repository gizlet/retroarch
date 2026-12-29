#!/bin/sh
# Host-side tests for app/input-config and shell script hygiene.
# Runs on any POSIX host (macOS or Linux) with a mocked `gizlet` CLI.
#
# Optional mode for CI smoke testing:
#   tests/input_config.sh --emit-fixture OUT_DIR
# runs the test suite and also writes a default launch.cfg / autoconfig pair
# into OUT_DIR for RetroArch to load under QEMU.
set -eu

project=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
input_config=$project/app/input-config

emit_fixture=
if [ "${1:-}" = --emit-fixture ]; then
    [ $# -eq 2 ] || { echo "usage: $0 [--emit-fixture OUT_DIR]" >&2; exit 2; }
    emit_fixture=$2
elif [ $# -ne 0 ]; then
    echo "usage: $0 [--emit-fixture OUT_DIR]" >&2
    exit 2
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

assert_line() {
    file=$1
    expected=$2
    grep -Fxq -- "$expected" "$file" || {
        echo "Expected line in $file: $expected" >&2
        echo "--- actual $file ---" >&2
        cat "$file" >&2
        fail "missing expected line"
    }
}

assert_absent() {
    file=$1
    pattern=$2
    if grep -Eq -- "$pattern" "$file"; then
        echo "Unexpected match for '$pattern' in $file:" >&2
        grep -En -- "$pattern" "$file" >&2
        fail "unexpected line present"
    fi
}

make_mock() {
    script=$1
    payload=$2
    cat > "$script" <<EOF
#!/bin/sh
set -eu
if [ "\$#" -ne 3 ] || [ "\$1" != input ] || [ "\$2" != resolve ] || [ "\$3" != --sh ]; then
    echo "unexpected args: \$*" >&2
    exit 2
fi
cat <<'GIZLET_EOF'
$payload
GIZLET_EOF
EOF
    chmod 0755 "$script"
}

default_payload='GIZLET_INPUT_VERSION=1
GIZLET_INPUT_FROM_FILE=0
GIZLET_SWAP_AB_RESOLVED=0
GIZLET_GAMEPAD_UP=dpad_up
GIZLET_GAMEPAD_DOWN=dpad_down
GIZLET_GAMEPAD_LEFT=dpad_left
GIZLET_GAMEPAD_RIGHT=dpad_right
GIZLET_GAMEPAD_A=east
GIZLET_GAMEPAD_B=south
GIZLET_GAMEPAD_X=north
GIZLET_GAMEPAD_Y=west
GIZLET_GAMEPAD_L1=left_shoulder
GIZLET_GAMEPAD_R1=right_shoulder
GIZLET_GAMEPAD_L2=left_trigger
GIZLET_GAMEPAD_R2=right_trigger
GIZLET_GAMEPAD_SELECT=back
GIZLET_GAMEPAD_START=start
GIZLET_GAMEPAD_L3=left_stick
GIZLET_GAMEPAD_R3=right_stick
GIZLET_KEYBOARD_UP=ArrowUp,KeyW
GIZLET_KEYBOARD_DOWN=ArrowDown,KeyS
GIZLET_KEYBOARD_LEFT=ArrowLeft,KeyA
GIZLET_KEYBOARD_RIGHT=ArrowRight,KeyD
GIZLET_KEYBOARD_A=Space,Enter,KeyK
GIZLET_KEYBOARD_B=Backspace,KeyJ
GIZLET_KEYBOARD_X=KeyI
GIZLET_KEYBOARD_Y=KeyU
GIZLET_KEYBOARD_L1=KeyQ
GIZLET_KEYBOARD_R1=KeyE
GIZLET_KEYBOARD_L2=KeyZ
GIZLET_KEYBOARD_R2=KeyC
GIZLET_KEYBOARD_SELECT=KeyO
GIZLET_KEYBOARD_START=KeyP
GIZLET_KEYBOARD_L3=
GIZLET_KEYBOARD_R3=
GIZLET_KEYBOARD_LEFT_STICK_UP=
GIZLET_KEYBOARD_LEFT_STICK_DOWN=
GIZLET_KEYBOARD_LEFT_STICK_LEFT=
GIZLET_KEYBOARD_LEFT_STICK_RIGHT=
GIZLET_KEYBOARD_RIGHT_STICK_UP=KeyR
GIZLET_KEYBOARD_RIGHT_STICK_DOWN=KeyF
GIZLET_KEYBOARD_RIGHT_STICK_LEFT=
GIZLET_KEYBOARD_RIGHT_STICK_RIGHT=
GIZLET_DEADZONE_LEFT=0.2
GIZLET_DEADZONE_RIGHT=0.18'

# 1. Syntax check every shell script in the repository.
for script in \
    "$project/app/launch.sh" \
    "$project/app/session" \
    "$project/app/find-games" \
    "$project/app/input-config" \
    "$project/config/start" \
    "$project/scripts/ci.sh" \
    "$project/scripts/package.sh" \
    "$project/tests/smoke.sh" \
    "$project/tests/no-root.sh" \
    "$project/tests/input_config.sh"
do
    sh -n "$script" || fail "syntax error in $script"
done

# 2. Guardrail: no direct GIZLET_SWAP_AB reads (only GIZLET_SWAP_AB_RESOLVED) or
# static autoconfig tables in app/ or config/.
if grep -rnE 'GIZLET_SWAP_AB([^_]|$)' "$project/app" "$project/config"; then
    fail "direct GIZLET_SWAP_AB reference found in app/ or config/"
fi
[ ! -e "$project/config/autoconfig" ] || fail "static config/autoconfig should be removed"

# 3. Default resolved mapping.
mock_default=$work/mock-default
make_mock "$mock_default" "$default_payload"
out_default=$work/out-default
"$input_config" "$out_default" /media/tf2 "$mock_default"

launch=$out_default/launch.cfg
auto=$out_default/autoconfig/'Microsoft X-Box 360 pad.cfg'
assert_line "$launch" 'rgui_browser_directory = "/media/tf2"'
assert_line "$launch" 'menu_swap_ok_cancel_buttons = "false"'
assert_line "$launch" 'input_analog_deadzone = "0.2"'
assert_line "$launch" 'input_player1_up = "up"'
assert_line "$launch" 'input_player1_down = "down"'
assert_line "$launch" 'input_player1_left = "left"'
assert_line "$launch" 'input_player1_right = "right"'
assert_line "$launch" 'input_player1_a = "space"'
assert_line "$launch" 'input_player1_b = "backspace"'
assert_line "$launch" 'input_player1_x = "i"'
assert_line "$launch" 'input_player1_y = "u"'
assert_line "$launch" 'input_player1_l = "q"'
assert_line "$launch" 'input_player1_r = "e"'
assert_line "$launch" 'input_player1_l2 = "z"'
assert_line "$launch" 'input_player1_r2 = "c"'
assert_line "$launch" 'input_player1_select = "o"'
assert_line "$launch" 'input_player1_start = "p"'
assert_line "$launch" 'input_player1_l3 = "nul"'
assert_line "$launch" 'input_player1_r3 = "nul"'
assert_line "$launch" 'input_player1_l_y_minus = "nul"'
assert_line "$launch" 'input_player1_l_y_plus = "nul"'
assert_line "$launch" 'input_player1_l_x_minus = "nul"'
assert_line "$launch" 'input_player1_l_x_plus = "nul"'
assert_line "$launch" 'input_player1_r_y_minus = "r"'
assert_line "$launch" 'input_player1_r_y_plus = "f"'
assert_line "$launch" 'input_player1_r_x_minus = "nul"'
assert_line "$launch" 'input_player1_r_x_plus = "nul"'
assert_line "$launch" 'input_enable_hotkey = "o"'
assert_line "$launch" 'input_menu_toggle = "i"'
assert_line "$launch" 'input_load_state = "q"'
assert_line "$launch" 'input_save_state = "e"'
assert_line "$launch" 'input_toggle_fast_forward = "c"'

assert_line "$auto" 'input_driver = "udev"'
assert_line "$auto" 'input_device = "Microsoft X-Box 360 pad"'
assert_line "$auto" 'input_device_display_name = "Xbox 360 Controller"'
assert_line "$auto" 'input_vendor_id = "1118"'
assert_line "$auto" 'input_product_id = "654"'
assert_line "$auto" 'input_b_btn = "0"'
assert_line "$auto" 'input_a_btn = "1"'
assert_line "$auto" 'input_x_btn = "3"'
assert_line "$auto" 'input_y_btn = "2"'
assert_line "$auto" 'input_l_btn = "4"'
assert_line "$auto" 'input_r_btn = "5"'
assert_line "$auto" 'input_l2_axis = "+2"'
assert_line "$auto" 'input_r2_axis = "+5"'
assert_line "$auto" 'input_select_btn = "6"'
assert_line "$auto" 'input_start_btn = "7"'
assert_line "$auto" 'input_l3_btn = "9"'
assert_line "$auto" 'input_r3_btn = "10"'
assert_line "$auto" 'input_up_btn = "h0up"'
assert_line "$auto" 'input_down_btn = "h0down"'
assert_line "$auto" 'input_left_btn = "h0left"'
assert_line "$auto" 'input_right_btn = "h0right"'
assert_line "$auto" 'input_l_x_plus_axis = "+0"'
assert_line "$auto" 'input_l_x_minus_axis = "-0"'
assert_line "$auto" 'input_l_y_plus_axis = "+1"'
assert_line "$auto" 'input_l_y_minus_axis = "-1"'
assert_line "$auto" 'input_r_x_plus_axis = "+3"'
assert_line "$auto" 'input_r_x_minus_axis = "-3"'
assert_line "$auto" 'input_r_y_plus_axis = "+4"'
assert_line "$auto" 'input_r_y_minus_axis = "-4"'
assert_line "$auto" 'input_enable_hotkey_btn = "6"'
assert_line "$auto" 'input_menu_toggle_btn = "3"'
assert_line "$auto" 'input_load_state_btn = "4"'
assert_line "$auto" 'input_save_state_btn = "5"'
assert_line "$auto" 'input_toggle_fast_forward_axis = "+5"'

# 4. Swapped A/B sets menu_swap_ok_cancel_buttons without double-swapping autoconfig.
swapped_payload=$(printf '%s\n' "$default_payload" | sed \
    -e 's/^GIZLET_SWAP_AB_RESOLVED=0$/GIZLET_SWAP_AB_RESOLVED=1/' \
    -e 's/^GIZLET_GAMEPAD_A=east$/GIZLET_GAMEPAD_A=south/' \
    -e 's/^GIZLET_GAMEPAD_B=south$/GIZLET_GAMEPAD_B=east/')
mock_swapped=$work/mock-swapped
make_mock "$mock_swapped" "$swapped_payload"
out_swapped=$work/out-swapped
"$input_config" "$out_swapped" /home "$mock_swapped"

assert_line "$out_swapped/launch.cfg" 'menu_swap_ok_cancel_buttons = "true"'
assert_line "$out_swapped/launch.cfg" 'input_player1_a = "space"'
assert_line "$out_swapped/launch.cfg" 'input_player1_b = "backspace"'
assert_line "$out_swapped/autoconfig/Microsoft X-Box 360 pad.cfg" 'input_b_btn = "0"'
assert_line "$out_swapped/autoconfig/Microsoft X-Box 360 pad.cfg" 'input_a_btn = "1"'

# 4b. Custom face-button mapping with GIZLET_SWAP_AB_RESOLVED=1 preserves the
# resolved primary A/B bindings instead of forcing east/south.
custom_swapped_payload=$(printf '%s\n' "$default_payload" | sed \
    -e 's/^GIZLET_INPUT_FROM_FILE=0$/GIZLET_INPUT_FROM_FILE=1/' \
    -e 's/^GIZLET_SWAP_AB_RESOLVED=0$/GIZLET_SWAP_AB_RESOLVED=1/' \
    -e 's/^GIZLET_GAMEPAD_A=east$/GIZLET_GAMEPAD_A=west,south/' \
    -e 's/^GIZLET_GAMEPAD_B=south$/GIZLET_GAMEPAD_B=north,east/' \
    -e 's/^GIZLET_GAMEPAD_X=north$/GIZLET_GAMEPAD_X=east/' \
    -e 's/^GIZLET_GAMEPAD_Y=west$/GIZLET_GAMEPAD_Y=south/')
mock_custom_swapped=$work/mock-custom-swapped
make_mock "$mock_custom_swapped" "$custom_swapped_payload"
out_custom_swapped=$work/out-custom-swapped
"$input_config" "$out_custom_swapped" /home "$mock_custom_swapped"

assert_line "$out_custom_swapped/launch.cfg" 'menu_swap_ok_cancel_buttons = "true"'
assert_line "$out_custom_swapped/autoconfig/Microsoft X-Box 360 pad.cfg" 'input_b_btn = "2"'
assert_line "$out_custom_swapped/autoconfig/Microsoft X-Box 360 pad.cfg" 'input_a_btn = "3"'
assert_line "$out_custom_swapped/autoconfig/Microsoft X-Box 360 pad.cfg" 'input_x_btn = "1"'
assert_line "$out_custom_swapped/autoconfig/Microsoft X-Box 360 pad.cfg" 'input_y_btn = "0"'

# 5. GIZLET_SWAP_AB in environment is ignored directly; resolved output wins.
out_override=$work/out-override
GIZLET_SWAP_AB=1 "$input_config" "$out_override" /media/tf2 "$mock_default"
assert_line "$out_override/launch.cfg" 'menu_swap_ok_cancel_buttons = "false"'

# 6. Custom gamepad remap, multi-binding fallback, unbound buttons, deadzone, and
# diverse W3C key translations.
custom_payload='GIZLET_INPUT_VERSION=1
GIZLET_INPUT_FROM_FILE=1
GIZLET_SWAP_AB_RESOLVED=0
GIZLET_GAMEPAD_UP=dpad_up
GIZLET_GAMEPAD_DOWN=dpad_down
GIZLET_GAMEPAD_LEFT=dpad_left
GIZLET_GAMEPAD_RIGHT=dpad_right
GIZLET_GAMEPAD_A=future_pos,north
GIZLET_GAMEPAD_B=west
GIZLET_GAMEPAD_X=east
GIZLET_GAMEPAD_Y=south
GIZLET_GAMEPAD_L1=left_trigger
GIZLET_GAMEPAD_R1=right_trigger
GIZLET_GAMEPAD_L2=left_shoulder
GIZLET_GAMEPAD_R2=right_shoulder
GIZLET_GAMEPAD_SELECT=left_stick
GIZLET_GAMEPAD_START=start
GIZLET_GAMEPAD_L3=
GIZLET_GAMEPAD_R3=guide
GIZLET_KEYBOARD_UP=UnknownKey,Digit0
GIZLET_KEYBOARD_DOWN=Digit9
GIZLET_KEYBOARD_LEFT=BracketLeft
GIZLET_KEYBOARD_RIGHT=BracketRight
GIZLET_KEYBOARD_A=Equal,Space
GIZLET_KEYBOARD_B=Minus
GIZLET_KEYBOARD_X=Backslash
GIZLET_KEYBOARD_Y=Semicolon
GIZLET_KEYBOARD_L1=Quote
GIZLET_KEYBOARD_R1=Backquote
GIZLET_KEYBOARD_L2=Comma
GIZLET_KEYBOARD_R2=Period
GIZLET_KEYBOARD_SELECT=Slash
GIZLET_KEYBOARD_START=Enter
GIZLET_KEYBOARD_L3=KeyA
GIZLET_KEYBOARD_R3=KeyZ
GIZLET_KEYBOARD_LEFT_STICK_UP=
GIZLET_KEYBOARD_LEFT_STICK_DOWN=
GIZLET_KEYBOARD_LEFT_STICK_LEFT=
GIZLET_KEYBOARD_LEFT_STICK_RIGHT=
GIZLET_KEYBOARD_RIGHT_STICK_UP=
GIZLET_KEYBOARD_RIGHT_STICK_DOWN=
GIZLET_KEYBOARD_RIGHT_STICK_LEFT=
GIZLET_KEYBOARD_RIGHT_STICK_RIGHT=
GIZLET_DEADZONE_LEFT=0.35
GIZLET_DEADZONE_RIGHT=0.9'
mock_custom=$work/mock-custom
make_mock "$mock_custom" "$custom_payload"
out_custom=$work/out-custom
"$input_config" "$out_custom" '/media/tf2/My Games/NES\SNES' "$mock_custom"

launch=$out_custom/launch.cfg
auto=$out_custom/autoconfig/'Microsoft X-Box 360 pad.cfg'
assert_line "$launch" 'rgui_browser_directory = "/media/tf2/My Games/NES\SNES"'
assert_line "$launch" 'menu_swap_ok_cancel_buttons = "false"'
assert_line "$launch" 'input_analog_deadzone = "0.35"'
assert_line "$launch" 'input_player1_up = "num0"'
assert_line "$launch" 'input_player1_down = "num9"'
assert_line "$launch" 'input_player1_left = "leftbracket"'
assert_line "$launch" 'input_player1_right = "rightbracket"'
assert_line "$launch" 'input_player1_a = "equals"'
assert_line "$launch" 'input_player1_b = "minus"'
assert_line "$launch" 'input_player1_x = "backslash"'
assert_line "$launch" 'input_player1_y = "semicolon"'
assert_line "$launch" 'input_player1_l = "quote"'
assert_line "$launch" 'input_player1_r = "backquote"'
assert_line "$launch" 'input_player1_l2 = "comma"'
assert_line "$launch" 'input_player1_r2 = "period"'
assert_line "$launch" 'input_player1_select = "slash"'
assert_line "$launch" 'input_player1_start = "enter"'
assert_line "$launch" 'input_player1_l3 = "a"'
assert_line "$launch" 'input_player1_r3 = "z"'
assert_line "$launch" 'input_enable_hotkey = "slash"'
assert_line "$launch" 'input_menu_toggle = "backslash"'
assert_line "$launch" 'input_load_state = "quote"'
assert_line "$launch" 'input_save_state = "backquote"'
assert_line "$launch" 'input_toggle_fast_forward = "period"'

assert_line "$auto" 'input_a_btn = "3"'
assert_line "$auto" 'input_b_btn = "2"'
assert_line "$auto" 'input_x_btn = "1"'
assert_line "$auto" 'input_y_btn = "0"'
assert_line "$auto" 'input_l_axis = "+2"'
assert_line "$auto" 'input_r_axis = "+5"'
assert_line "$auto" 'input_l2_btn = "4"'
assert_line "$auto" 'input_r2_btn = "5"'
assert_line "$auto" 'input_select_btn = "9"'
assert_line "$auto" 'input_r3_btn = "8"'
assert_absent "$auto" '^input_l3_(btn|axis) ='
assert_line "$auto" 'input_enable_hotkey_btn = "9"'
assert_line "$auto" 'input_menu_toggle_btn = "1"'
assert_line "$auto" 'input_load_state_axis = "+2"'
assert_line "$auto" 'input_save_state_axis = "+5"'
assert_line "$auto" 'input_toggle_fast_forward_btn = "5"'

# 7. Unbound SELECT disables hotkeys instead of leaving them unguarded.
no_select_payload=$(printf '%s\n' "$default_payload" | sed \
    -e 's/^GIZLET_GAMEPAD_SELECT=.*$/GIZLET_GAMEPAD_SELECT=/' \
    -e 's/^GIZLET_KEYBOARD_SELECT=.*$/GIZLET_KEYBOARD_SELECT=/')
mock_no_select=$work/mock-no-select
make_mock "$mock_no_select" "$no_select_payload"
out_no_select=$work/out-no-select
"$input_config" "$out_no_select" /media/tf2 "$mock_no_select"

assert_line "$out_no_select/launch.cfg" 'input_player1_select = "nul"'
assert_line "$out_no_select/launch.cfg" 'input_enable_hotkey = "nul"'
assert_line "$out_no_select/launch.cfg" 'input_menu_toggle = "nul"'
assert_line "$out_no_select/launch.cfg" 'input_load_state = "nul"'
assert_line "$out_no_select/launch.cfg" 'input_save_state = "nul"'
assert_line "$out_no_select/launch.cfg" 'input_toggle_fast_forward = "nul"'
assert_absent "$out_no_select/autoconfig/Microsoft X-Box 360 pad.cfg" '^input_(select|enable_hotkey|menu_toggle|load_state|save_state|toggle_fast_forward)_(btn|axis) ='

# 8. Error and injection hardening.
mock_fail=$work/mock-fail
printf '#!/bin/sh\nexit 2\n' > "$mock_fail"
chmod 0755 "$mock_fail"
if "$input_config" "$work/out-fail" /media/tf2 "$mock_fail" 2>/dev/null; then
    fail "expected failure when gizlet input resolve exits non-zero"
fi

bad_ver_payload=$(printf '%s\n' "$default_payload" | sed 's/^GIZLET_INPUT_VERSION=1$/GIZLET_INPUT_VERSION=2/')
mock_bad_ver=$work/mock-bad-ver
make_mock "$mock_bad_ver" "$bad_ver_payload"
if "$input_config" "$work/out-bad-ver" /media/tf2 "$mock_bad_ver" 2>/dev/null; then
    fail "expected failure on unsupported GIZLET_INPUT_VERSION"
fi
[ ! -e "$work/out-bad-ver/launch.cfg" ] || fail "launch.cfg should not be written on validation error"

bad_dz_payload=$(printf '%s\n' "$default_payload" | sed 's/^GIZLET_DEADZONE_LEFT=0.2$/GIZLET_DEADZONE_LEFT=1.5/')
mock_bad_dz=$work/mock-bad-dz
make_mock "$mock_bad_dz" "$bad_dz_payload"
if "$input_config" "$work/out-bad-dz" /media/tf2 "$mock_bad_dz" 2>/dev/null; then
    fail "expected failure on out-of-range deadzone"
fi

if "$input_config" "$work/out-bad-browse" '/media/"tf2' "$mock_default" 2>/dev/null; then
    fail "expected failure on browse directory containing double quote"
fi

pwn_marker=$work/pwned
inject_payload=$(printf '%s\n' "$default_payload" | sed "s|^GIZLET_GAMEPAD_A=east\$|GIZLET_GAMEPAD_A=\$(touch $pwn_marker)|")
mock_inject=$work/mock-inject
make_mock "$mock_inject" "$inject_payload"
"$input_config" "$work/out-inject" /media/tf2 "$mock_inject"
[ ! -e "$pwn_marker" ] || fail "shell metacharacters in resolver output were executed"
assert_absent "$work/out-inject/autoconfig/Microsoft X-Box 360 pad.cfg" '^input_a_(btn|axis) ='

if [ -n "$emit_fixture" ]; then
    "$input_config" "$emit_fixture" /media/tf2 "$mock_default"
fi

echo "tests/input_config.sh: all checks passed"
