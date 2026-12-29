"use strict";

const $ = (selector) => document.querySelector(selector);
const $$ = (selector) => document.querySelectorAll(selector);

// A film made of subtitles only: start and end in seconds, the line from the viewer's file, the title's own.

const length = 48;
const introEnds = 6;
const cues = [
  [0.5, 5.8, "[nhạc mở đầu]", "[opening music]"],
  [6, 12, "Đây là trình phát. Hình đen là do DRM.", "This is the player. The picture is black because of DRM."],
  [12.4, 18.4, "Hai phụ đề cùng lúc: của bạn từ file ở trên, của phim ở dưới.", "Two subtitles at once: yours from a file on top, the film's own below."],
  [18.8, 24.6, "File chạy sớm hay muộn thì chỉnh độ trễ cho khớp.", "If your file runs early or late, set the delay until it fits."],
  [25, 30.6, "Đổi sang tập khác mà không cần thoát phim.", "Switch to another episode without leaving the film."],
  [31, 37, "Thoát ra thì phim thu nhỏ lại và vẫn phát tiếp.", "Leave, and the film shrinks into a small bar that keeps playing."],
  [37.4, 43, "Dừng lúc nào cũng được. Lần sau xem tiếp đúng chỗ đó.", "Stop any time. Next time it starts from the same place."],
  [43.4, 48, "Hết phim. Giờ chọn phim thật thôi.", "The end. Now go and pick a real one."],
];
const fileLine = 2;
const titleLine = 3;

const player = $("#player");
const mini = $("#mini");
const scrubber = $("#scrubber");
const tracks = $("#tracks");
const prompt = $("#prompt");
const calm = matchMedia("(prefers-reduced-motion: reduce)");

// Without motion the film waits on the cue that shows both subtitles.
let time = calm.matches ? 14 : 0;
let isPlaying = false;
let track = "file";
let lastTrack = "file";
let delay = 0;
let isInView = false;
/** True once the visitor has used the controls: only then does the film follow them down the page. */
let isChosen = false;
let lastFrame = 0;

const line = (at, column) => cues.find(([start, end]) => at >= start && at < end)?.[column] ?? "";
const clock = (seconds) => `${Math.floor(seconds / 60)}:${String(Math.floor(seconds % 60)).padStart(2, "0")}`;

function setText(el, text) {
  if (el.textContent !== text) el.textContent = text;
}

function draw() {
  const showsFile = track === "file";
  const showsTitle = track === "title" || (showsFile && $("#dual").checked);
  setText($(".sub--file"), showsFile ? line(time - delay, fileLine) : "");
  setText($(".sub--title"), showsTitle ? line(time, titleLine) : "");

  const played = time / length;
  scrubber.value = time;
  scrubber.style.setProperty("--played", `${played * 100}%`);
  scrubber.setAttribute("aria-valuetext", clock(time));
  setText($("#elapsed"), clock(time));
  setText($("#remaining"), "-" + clock(length - Math.floor(time)));

  for (const button of $$("[data-toggle]")) {
    const icon = isPlaying ? "#i-pause" : "#i-play";
    const use = button.querySelector("use");
    if (use.getAttribute("href") !== icon) use.setAttribute("href", icon);
    button.setAttribute("aria-label", isPlaying ? "Pause" : "Play");
  }

  const offer = time < introEnds ? "Skip Intro" : time >= length ? "Watch Again" : "";
  if (!offer && document.activeElement === prompt) player.focus({ preventScroll: true });
  prompt.hidden = !offer;
  setText(prompt, offer);

  setText($("#delay"), `${delay.toFixed(1)} s`);
  $("#file-options").toggleAttribute("data-off", !showsFile);
  $("#dual").disabled = !showsFile;
  for (const button of $$("[data-delay]")) button.disabled = !showsFile;
  for (const input of $$("[name=track]")) input.checked = input.value === track;

  setText($("#mini-line"), line(time, titleLine));
  $("#mini-progress").style.transform = `scaleX(${played})`;
}

function frame(now) {
  if (!isPlaying) return;
  time = Math.min(time + Math.min((now - lastFrame) / 1000, 0.5), length);
  lastFrame = now;
  if (time >= length) {
    isPlaying = false;
    mini.hidden = true;
  }
  draw();
  requestAnimationFrame(frame);
}

function setPlaying(value) {
  if (value === isPlaying) return;
  if (value && time >= length) time = 0;
  isPlaying = value;
  if (isPlaying) {
    lastFrame = performance.now();
    requestAnimationFrame(frame);
  }
  draw();
}

function seek(to) {
  time = Math.min(Math.max(to, 0), length);
  draw();
}

function setTrack(value) {
  if (value !== "off") lastTrack = value;
  track = value;
  draw();
}

function acceptPrompt() {
  if (time < introEnds) seek(introEnds);
  else if (time >= length) setPlaying(true);
}

function showTracks(value) {
  tracks.hidden = !value;
  $("#captions").setAttribute("aria-expanded", String(value));
}

function toggleFullscreen() {
  if (document.fullscreenElement) document.exitFullscreen();
  else player.requestFullscreen?.().catch(() => { /* The browser may refuse; the demo works without it. */ });
}

const keys = {
  " ": () => setPlaying(!isPlaying),
  ArrowLeft: () => seek(time - 10),
  ArrowRight: () => seek(time + 10),
  c: () => setTrack(track === "off" ? lastTrack : "off"),
  f: toggleFullscreen,
  Enter: acceptPrompt,
  Escape: () => showTracks(false),
};

player.addEventListener("keydown", (event) => {
  if (event.metaKey || event.ctrlKey || event.altKey) return;
  const isControl = event.target !== player;
  // A focused button or slider keeps its own keys.
  if (isControl && [" ", "Enter", "ArrowLeft", "ArrowRight"].includes(event.key)) return;
  const action = keys[event.key.length === 1 ? event.key.toLowerCase() : event.key];
  if (!action) return;
  if (event.key === "Escape" && !tracks.hidden && tracks.contains(event.target)) $("#captions").focus();
  event.preventDefault();
  isChosen = true;
  action();
});

player.addEventListener("click", (event) => {
  isChosen = true;
  if (event.target.closest("button, input, label, .tracks, .transport, .options")) return;
  if (getSelection()?.toString()) return;
  if (!tracks.hidden) showTracks(false);
  else setPlaying(!isPlaying);
});

for (const button of $$("[data-toggle]")) button.addEventListener("click", () => setPlaying(!isPlaying));
$("#back").addEventListener("click", () => seek(time - 10));
$("#forward").addEventListener("click", () => seek(time + 10));
$("#captions").addEventListener("click", () => showTracks(tracks.hidden));
$("#fullscreen").addEventListener("click", toggleFullscreen);
$("#fullscreen").hidden = !document.fullscreenEnabled;
prompt.addEventListener("click", acceptPrompt);
scrubber.addEventListener("input", () => seek(Number(scrubber.value)));
$("#dual").addEventListener("change", draw);
for (const input of $$("[name=track]")) input.addEventListener("change", () => setTrack(input.value));
for (const button of $$("[data-delay]")) {
  button.addEventListener("click", () => {
    delay = Math.min(Math.max(delay + Number(button.dataset.delay), -5), 5);
    draw();
  });
}
$("#mini-open").addEventListener("click", () => player.focus({ preventScroll: true }));
$("#mini-close").addEventListener("click", () => {
  mini.hidden = true;
  setPlaying(false);
});

let hasStarted = false;
new IntersectionObserver(([entry]) => {
  isInView = entry.intersectionRatio >= 0.35;
  if (isInView) {
    mini.hidden = true;
    if (!hasStarted && !calm.matches) setPlaying(true);
    hasStarted = true;
  } else if (isPlaying && isChosen) {
    mini.hidden = false;
  } else {
    // Nobody asked for the film, so it stops here and waits.
    setPlaying(false);
    if (!isChosen) hasStarted = false;
  }
}, { threshold: [0, 0.35] }).observe(player);

$("#copy").addEventListener("click", async (event) => {
  const button = event.currentTarget;
  try {
    await navigator.clipboard.writeText($("#command").textContent);
    button.textContent = "Copied";
  } catch {
    button.textContent = "Copy it by hand";
  }
  setTimeout(() => { button.textContent = "Copy"; }, 2000);
});

draw();
