# M6.2 independent review

```sh
XDG_DATA_HOME="$(mktemp -d)" timeout 35s .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m62.gd" -- --menu
```

I projected every preview mesh triangle into its 720 × 280 camera image and expected all vertices inside. The initial garage cropped all three models at the bottom. Maximum projected y was 322, 326 and 341. I reported this and reran after the camera change. Maximum y fell to 262, 265 and 277 respectively, all in frame.

The launcher tolerated an out-of-range model and a string in the ABS field. Cancellation followed by a stale selection left preferences intact. A directory at the temporary save path caused an explicit save failure and left the selection unchanged. After restoring the save path I chose coupe, compact, then rally with different assist combinations. I applied launcher settings after each selection, drove the test track and returned to the menu. Physics, mesh, assist choices and saved model matched each selection. The final command exited 0. My initial fixture invocation omitted the required menu flag and timed out. Headless checks do not establish rendered appearance, usability with a mouse or subjective handling.
