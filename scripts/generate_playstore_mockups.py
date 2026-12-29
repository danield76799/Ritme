#!/usr/bin/env python3
"""Genereer Play Store screenshots (1080x1920) en feature graphics (1024x500)
voor Ritme in Nederlands (nl-NL) en Engels (en-US).

Rendert schone HTML/CSS/SVG mockups met het echte Manrope-font uit assets/fonts/
via headless Google Chrome, en schrijft direct naar de fastlane metadata-mappen
zodat zowel fastlane als scripts/play_upload.py ze direct kunnen uploaden.
"""

from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent.parent
FONT_DIR = (ROOT / "assets" / "fonts").resolve()
META_DIR = ROOT / "android" / "fastlane" / "metadata" / "android"

LOGO_SVG = """
<svg viewBox="0 0 120 120" xmlns="http://www.w3.org/2000/svg">
  <defs>
    <linearGradient id="lg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#5AC3D2"/>
      <stop offset="100%" stop-color="#3C99A8"/>
    </linearGradient>
  </defs>
  <rect width="120" height="120" rx="28" fill="url(#lg)"/>
  <path d="M48 26 h24 a8 8 0 0 1 8 8 v14 h14 a8 8 0 0 1 8 8 v20 a8 8 0 0 1 -8 8 h-14 v14 a8 8 0 0 1 -8 8 h-24 a8 8 0 0 1 -8 -8 v-14 h-14 a8 8 0 0 1 -8 -8 v-20 a8 8 0 0 1 8 -8 h14 v-14 a8 8 0 0 1 8 -8 z" fill="#FFFFFF"/>
  <path d="M60 76 C60 76 42 64.5 42 53.5 C42 47.5 46.8 43 52.2 43 C55.8 43 58.6 45 60 47.6 C61.4 45 64.2 43 67.8 43 C73.2 43 78 47.5 78 53.5 C78 64.5 60 76 60 76 Z" fill="#46A6B5"/>
  <polyline points="72,93 80,93 84,82 89,102 94,88 98,93 108,93" fill="none" stroke="#FFFFFF" stroke-width="3.6" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
"""

BASE_CSS = f"""
@font-face {{
  font-family: 'Manrope';
  src: url('file://{FONT_DIR}/Manrope-Regular.ttf') format('truetype');
  font-weight: 400;
}}
@font-face {{
  font-family: 'Manrope';
  src: url('file://{FONT_DIR}/Manrope-Medium.ttf') format('truetype');
  font-weight: 500;
}}
@font-face {{
  font-family: 'Manrope';
  src: url('file://{FONT_DIR}/Manrope-SemiBold.ttf') format('truetype');
  font-weight: 600;
}}
@font-face {{
  font-family: 'Manrope';
  src: url('file://{FONT_DIR}/Manrope-Bold.ttf') format('truetype');
  font-weight: 700;
}}
* {{ box-sizing: border-box; margin: 0; padding: 0; }}
body {{
  font-family: 'Manrope', 'Noto Sans', sans-serif;
  -webkit-font-smoothing: antialiased;
  overflow: hidden;
}}
"""


def phone_shell_html(headline: str, subtitle: str, app_title: str, screen_html: str) -> str:
    return f"""<!DOCTYPE html>
<html><head><meta charset="utf-8"><style>
{BASE_CSS}
body {{
  width: 1080px;
  height: 1920px;
  background: radial-gradient(circle at 18% 12%, #62C3D1 0%, #8FD6DF 28%, #D9F1F4 68%, #EEF8F9 100%);
  position: relative;
  display: flex;
  flex-direction: column;
  align-items: center;
  padding-top: 84px;
}}
.bg-orb-1 {{
  position: absolute;
  width: 720px; height: 720px;
  border-radius: 50%;
  background: rgba(255,255,255,0.28);
  top: -180px; right: -220px;
}}
.bg-orb-2 {{
  position: absolute;
  width: 960px; height: 960px;
  border-radius: 50%;
  background: rgba(79,178,193,0.12);
  bottom: -340px; left: -260px;
}}
.brand-pill {{
  position: relative; z-index: 2;
  display: flex; align-items: center; gap: 14px;
  background: rgba(255,255,255,0.78);
  padding: 10px 26px 10px 14px;
  border-radius: 999px;
  box-shadow: 0 6px 20px rgba(17,45,58,0.08);
  margin-bottom: 34px;
}}
.brand-pill svg {{ width: 42px; height: 42px; display: block; }}
.brand-pill span {{
  font-size: 30px; font-weight: 700; color: #13313E; letter-spacing: -0.4px;
}}
.headline {{
  position: relative; z-index: 2;
  font-size: 68px; font-weight: 700; line-height: 1.08;
  color: #0F2B38; text-align: center;
  max-width: 920px; letter-spacing: -1.5px;
  margin-bottom: 22px;
}}
.subtitle {{
  position: relative; z-index: 2;
  font-size: 33px; font-weight: 500; line-height: 1.3;
  color: #244C5C; text-align: center;
  max-width: 860px;
  margin-bottom: 58px;
}}
.phone-frame {{
  position: relative; z-index: 2;
  width: 760px; height: 1340px;
  background: #1B242B;
  border-radius: 68px;
  padding: 20px;
  box-shadow:
    0 42px 90px rgba(13, 45, 58, 0.28),
    0 12px 30px rgba(13, 45, 58, 0.14),
    inset 0 0 0 3px rgba(255,255,255,0.16);
}}
.phone-screen {{
  width: 100%; height: 100%;
  background: #F4F8F9;
  border-radius: 52px;
  overflow: hidden;
  display: flex;
  flex-direction: column;
  position: relative;
}}
.status-bar {{
  background: #47A9B8;
  color: #FFFFFF;
  display: flex; justify-content: space-between; align-items: center;
  padding: 20px 34px 10px;
  font-size: 20px; font-weight: 600;
}}
.camera-dot {{
  width: 22px; height: 22px; border-radius: 50%;
  background: #141C22;
}}
.app-bar {{
  background: #47A9B8;
  color: #FFFFFF;
  padding: 12px 30px 24px;
  display: flex; align-items: center; justify-content: space-between;
}}
.app-bar-title {{
  font-size: 32px; font-weight: 700; letter-spacing: -0.4px;
}}
.app-bar-icons {{ display: flex; gap: 18px; align-items: center; opacity: 0.92; }}
.screen-body {{
  flex: 1;
  padding: 24px 26px;
  display: flex;
  flex-direction: column;
  gap: 18px;
}}
.card {{
  background: #FFFFFF;
  border-radius: 24px;
  padding: 22px;
  box-shadow: 0 4px 16px rgba(15, 43, 56, 0.06);
  border: 1px solid rgba(15, 43, 56, 0.05);
}}
.nav-bar {{
  height: 18px;
  display: flex; justify-content: center; align-items: center;
  padding-bottom: 12px;
}}
.nav-pill {{
  width: 170px; height: 7px; border-radius: 99px;
  background: #CBD6DC;
}}
</style></head><body>
  <div class="bg-orb-1"></div>
  <div class="bg-orb-2"></div>
  <div class="brand-pill">{LOGO_SVG}<span>Ritme</span></div>
  <div class="headline">{headline}</div>
  <div class="subtitle">{subtitle}</div>
  <div class="phone-frame">
    <div class="phone-screen">
      <div class="status-bar">
        <span>09:41</span>
        <div class="camera-dot"></div>
        <span>5G • 94%</span>
      </div>
      <div class="app-bar">
        <div class="app-bar-title">{app_title}</div>
        <div class="app-bar-icons">
          <svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="white" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9"/><path d="M13.73 21a2 2 0 0 1-3.46 0"/></svg>
          <svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="white" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 1 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 1 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 1 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9c.26.6.85 1 1.51 1H21a2 2 0 1 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z"/></svg>
        </div>
      </div>
      <div class="screen-body">{screen_html}</div>
      <div class="nav-bar"><div class="nav-pill"></div></div>
    </div>
  </div>
</body></html>"""


def dashboard_body(tr: dict) -> str:
    days_html = "".join(
        f"""<div style="flex:1;text-align:center;padding:10px 4px;border-radius:16px;
        background:{'#47A9B8' if active else '#FFFFFF'};
        color:{'#FFFFFF' if active else '#2A4350'};
        box-shadow:0 2px 8px rgba(15,43,56,0.05);">
          <div style="font-size:16px;font-weight:600;opacity:{'0.9' if active else '0.65'};">{lbl}</div>
          <div style="font-size:21px;font-weight:700;margin-top:4px;">{num}</div>
          <div style="width:8px;height:8px;border-radius:50%;margin:6px auto 0;background:{'#FFFFFF' if active else '#4BB584'};"></div>
        </div>"""
        for lbl, num, active in tr["week"]
    )
    return f"""
    <div style="background:linear-gradient(135deg,#47A9B8,#338A99);border-radius:26px;padding:26px;color:#FFFFFF;box-shadow:0 10px 24px rgba(51,138,153,0.24);">
      <div style="display:flex;justify-content:space-between;align-items:flex-start;">
        <div>
          <div style="font-size:32px;font-weight:700;">{tr['greet']}</div>
          <div style="font-size:20px;opacity:0.88;margin-top:4px;">{tr['date']}</div>
        </div>
        <div style="background:rgba(255,255,255,0.22);padding:8px 16px;border-radius:999px;font-size:18px;font-weight:700;">🔥 {tr['streak']}</div>
      </div>
      <div style="display:flex;gap:12px;margin-top:20px;">
        <div style="background:rgba(255,255,255,0.2);padding:8px 16px;border-radius:999px;font-size:18px;font-weight:600;">☀️ {tr['wake']} 07:45</div>
        <div style="background:rgba(255,255,255,0.2);padding:8px 16px;border-radius:999px;font-size:18px;font-weight:600;">🌙 {tr['bed']} 23:00</div>
      </div>
    </div>

    <div style="display:flex;gap:8px;">{days_html}</div>

    <div style="display:flex;justify-content:space-between;align-items:center;padding:2px 4px;">
      <div style="font-size:24px;font-weight:700;color:#122E3A;">{tr['today_header']}</div>
      <div style="font-size:18px;font-weight:700;color:#2E8E66;background:#E5F6EE;padding:5px 14px;border-radius:999px;">✓ 4/4</div>
    </div>

    <div style="display:grid;grid-template-columns:1fr 1fr;gap:16px;">
      <div class="card" style="border-left:6px solid #D98A54;">
        <div style="font-size:22px;font-weight:700;color:#14303D;">{tr['t_mood']}</div>
        <div style="font-size:18px;color:#3E606E;margin-top:6px;">{tr['t_mood_sub']}</div>
        <div style="margin-top:14px;font-size:17px;font-weight:700;color:#2E8E66;">✓ {tr['logged']}</div>
      </div>
      <div class="card" style="border-left:6px solid #47A9B8;">
        <div style="font-size:22px;font-weight:700;color:#14303D;">{tr['t_sleep']}</div>
        <div style="font-size:18px;color:#3E606E;margin-top:6px;">{tr['t_sleep_sub']}</div>
        <div style="margin-top:14px;font-size:17px;font-weight:700;color:#2E8E66;">✓ {tr['logged']}</div>
      </div>
      <div class="card" style="border-left:6px solid #8A76C6;">
        <div style="font-size:22px;font-weight:700;color:#14303D;">{tr['t_med']}</div>
        <div style="font-size:18px;color:#3E606E;margin-top:6px;">{tr['t_med_sub']}</div>
        <div style="margin-top:14px;font-size:17px;font-weight:700;color:#2E8E66;">✓ 2/2</div>
      </div>
      <div class="card" style="border-left:6px solid #5EA87C;">
        <div style="font-size:22px;font-weight:700;color:#14303D;">{tr['t_srt']}</div>
        <div style="font-size:18px;color:#3E606E;margin-top:6px;">{tr['t_srt_sub']}</div>
        <div style="margin-top:14px;font-size:17px;font-weight:700;color:#2E8E66;">✓ 86%</div>
      </div>
    </div>

    <div style="font-size:24px;font-weight:700;color:#122E3A;padding:4px 4px 0;">{tr['overview']}</div>
    <div class="card" style="display:flex;justify-content:space-between;align-items:center;padding:20px 24px;">
      <div>
        <div style="font-size:21px;font-weight:700;color:#14303D;">{tr['sleep_avg']}</div>
        <div style="font-size:17px;color:#577482;margin-top:2px;">{tr['last_7d']}</div>
      </div>
      <div style="font-size:28px;font-weight:700;color:#368F9E;">{tr['sleep_val']}</div>
    </div>
    <div class="card" style="display:flex;justify-content:space-between;align-items:center;padding:20px 24px;">
      <div>
        <div style="font-size:21px;font-weight:700;color:#14303D;">{tr['rhythm_stab']}</div>
        <div style="font-size:17px;color:#577482;margin-top:2px;">{tr['rhythm_sub']}</div>
      </div>
      <div style="font-size:28px;font-weight:700;color:#3B986C;">86%</div>
    </div>
    """


def mood_body(tr: dict) -> str:
    pills = [
        ("#FFF0DF", "#E57A25", tr["m_high"], False),
        ("#FFF8E5", "#D9A026", tr["m_elev"], False),
        ("#E4F7EE", "#2F9E68", tr["m_stable"], True),
        ("#EBF4FD", "#3E84CC", tr["m_mild"], False),
        ("#E3ECF9", "#3B64B8", tr["m_low"], False),
    ]
    pills_html = "".join(
        f"""<div style="display:flex;justify-content:space-between;align-items:center;
        padding:22px 24px;border-radius:20px;background:{bg};
        border:{'3px solid ' + fg if sel else '2px solid transparent'};">
          <div style="display:flex;align-items:center;gap:16px;">
            <div style="width:18px;height:18px;border-radius:50%;background:{fg};"></div>
            <span style="font-size:23px;font-weight:700;color:#13303D;">{label}</span>
          </div>
          {'<div style="width:34px;height:34px;border-radius:50%;background:#2F9E68;color:white;display:flex;align-items:center;justify-content:center;font-size:20px;font-weight:700;">✓</div>' if sel else ''}
        </div>"""
        for bg, fg, label, sel in pills
    )
    return f"""
    <div style="display:flex;justify-content:space-between;align-items:center;">
      <span style="font-size:19px;font-weight:600;color:#4B6A78;">{tr['step']}</span>
      <span style="font-size:18px;font-weight:700;color:#3892A1;background:#E0F3F6;padding:6px 14px;border-radius:999px;">{tr['today_pill']}</span>
    </div>
    <div style="height:10px;background:#DCE8EC;border-radius:99px;overflow:hidden;">
      <div style="width:60%;height:100%;background:linear-gradient(90deg,#47A9B8,#5AC7B0);border-radius:99px;"></div>
    </div>

    <div style="font-size:32px;font-weight:700;color:#112D39;margin-top:8px;">{tr['mood_q']}</div>
    <div style="display:flex;flex-direction:column;gap:14px;">{pills_html}</div>

    <div class="card" style="margin-top:8px;padding:24px;">
      <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:14px;">
        <span style="font-size:22px;font-weight:700;color:#14303D;">{tr['energy']}</span>
        <span style="font-size:22px;font-weight:700;color:#3892A1;">52 / 100</span>
      </div>
      <div style="height:14px;border-radius:99px;background:linear-gradient(90deg,#4B88D8 0%,#49B886 50%,#EC8734 100%);position:relative;">
        <div style="position:absolute;left:50%;top:-7px;width:28px;height:28px;border-radius:50%;background:#FFFFFF;border:5px solid #2F9E68;box-shadow:0 3px 8px rgba(0,0,0,0.18);"></div>
      </div>
      <div style="display:flex;justify-content:space-between;font-size:16px;color:#5C7986;margin-top:10px;font-weight:600;">
        <span>{tr['e_low']}</span><span>{tr['e_bal']}</span><span>{tr['e_high']}</span>
      </div>
    </div>

    <div style="margin-top:auto;background:#47A9B8;color:#FFFFFF;text-align:center;padding:22px;border-radius:20px;font-size:24px;font-weight:700;box-shadow:0 8px 20px rgba(71,169,184,0.3);">
      {tr['next_btn']}
    </div>
    """


def medication_body(tr: dict) -> str:
    meds_html = ""
    for time_s, name, dose, done, accent in tr["meds"]:
        badge = (
            f'<div style="background:#E4F6EE;color:#268859;padding:10px 18px;border-radius:999px;font-size:18px;font-weight:700;">✓ {tr["taken"]}</div>'
            if done
            else f'<div style="background:#E6F4F7;color:#2E8493;padding:10px 18px;border-radius:999px;font-size:18px;font-weight:700;">🔔 {tr["planned"]}</div>'
        )
        meds_html += f"""
        <div class="card" style="display:flex;align-items:center;justify-content:space-between;padding:24px;border-left:7px solid {accent};">
          <div>
            <div style="font-size:19px;font-weight:700;color:{accent};margin-bottom:6px;">{time_s}</div>
            <div style="font-size:25px;font-weight:700;color:#122E3A;">{name}</div>
            <div style="font-size:19px;color:#55727F;margin-top:4px;">{dose}</div>
          </div>
          {badge}
        </div>
        """
    return f"""
    <div class="card" style="background:linear-gradient(135deg,#EDF8FA,#FFFFFF);display:flex;justify-content:space-between;align-items:center;">
      <div>
        <div style="font-size:18px;font-weight:600;color:#4D6E7B;">{tr['med_today']}</div>
        <div style="font-size:30px;font-weight:700;color:#122E3A;margin-top:4px;">{tr['med_progress']}</div>
      </div>
      <div style="width:78px;height:78px;border-radius:50%;background:conic-gradient(#3B9E70 0% 67%,#DCE9ED 67% 100%);display:flex;align-items:center;justify-content:center;">
        <div style="width:58px;height:58px;border-radius:50%;background:#FFFFFF;display:flex;align-items:center;justify-content:center;font-size:20px;font-weight:700;color:#122E3A;">67%</div>
      </div>
    </div>

    <div style="display:flex;flex-direction:column;gap:16px;">{meds_html}</div>

    <div class="card" style="margin-top:auto;background:#F0FAF7;border:1.5px solid #BFE5D5;display:flex;align-items:center;gap:18px;">
      <div style="width:52px;height:52px;border-radius:16px;background:#3B9E70;color:#FFFFFF;display:flex;align-items:center;justify-content:center;font-size:26px;">🔔</div>
      <div>
        <div style="font-size:21px;font-weight:700;color:#14382A;">{tr['rem_title']}</div>
        <div style="font-size:18px;color:#376452;margin-top:3px;">{tr['rem_sub']}</div>
      </div>
    </div>
    """


def stats_privacy_body(tr: dict) -> str:
    chips = "".join(
        f"""<div style="flex:1;text-align:center;padding:12px 8px;border-radius:999px;font-size:19px;font-weight:700;
        background:{'#47A9B8' if act else '#FFFFFF'};color:{'#FFFFFF' if act else '#355664'};
        box-shadow:0 2px 6px rgba(15,43,56,0.06);">{lbl}</div>"""
        for lbl, act in tr["periods"]
    )
    bars = [72, 82, 78, 86, 68, 84, 80]
    bars_html = "".join(
        f"""<div style="flex:1;display:flex;flex-direction:column;align-items:center;gap:8px;height:170px;justify-content:flex-end;">
          <div style="width:36px;height:{h}%;border-radius:10px 10px 4px 4px;background:linear-gradient(180deg,#53B9C8,#3B91A0);"></div>
          <span style="font-size:16px;font-weight:600;color:#5A7683;">{d}</span>
        </div>"""
        for h, d in zip(bars, tr["bar_days"])
    )
    return f"""
    <div style="display:flex;gap:10px;">{chips}</div>

    <div class="card">
      <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:14px;">
        <span style="font-size:23px;font-weight:700;color:#122E3A;">{tr['mood_trend']}</span>
        <span style="font-size:18px;font-weight:700;color:#2E8E66;background:#E5F6EE;padding:5px 12px;border-radius:999px;">{tr['stable_tag']}</span>
      </div>
      <svg viewBox="0 0 600 180" style="width:100%;height:175px;">
        <defs>
          <linearGradient id="area" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" stop-color="#47A9B8" stop-opacity="0.32"/>
            <stop offset="100%" stop-color="#47A9B8" stop-opacity="0.02"/>
          </linearGradient>
        </defs>
        <line x1="0" y1="40" x2="600" y2="40" stroke="#E5EEF1" stroke-width="2"/>
        <line x1="0" y1="90" x2="600" y2="90" stroke="#E5EEF1" stroke-width="2" stroke-dasharray="6 6"/>
        <line x1="0" y1="140" x2="600" y2="140" stroke="#E5EEF1" stroke-width="2"/>
        <path d="M 10 105 C 90 95, 130 70, 200 78 C 270 86, 330 62, 400 70 C 470 78, 520 58, 590 64 L 590 170 L 10 170 Z" fill="url(#area)"/>
        <path d="M 10 105 C 90 95, 130 70, 200 78 C 270 86, 330 62, 400 70 C 470 78, 520 58, 590 64" fill="none" stroke="#3A96A5" stroke-width="6" stroke-linecap="round"/>
        <circle cx="200" cy="78" r="8" fill="#FFFFFF" stroke="#3A96A5" stroke-width="4"/>
        <circle cx="400" cy="70" r="8" fill="#FFFFFF" stroke="#3A96A5" stroke-width="4"/>
        <circle cx="590" cy="64" r="9" fill="#3A96A5"/>
      </svg>
    </div>

    <div class="card">
      <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:14px;">
        <span style="font-size:23px;font-weight:700;color:#122E3A;">{tr['sleep_chart']}</span>
        <span style="font-size:20px;font-weight:700;color:#3A96A5;">{tr['sleep_chart_val']}</span>
      </div>
      <div style="display:flex;gap:10px;align-items:flex-end;">{bars_html}</div>
    </div>

    <div class="card" style="margin-top:auto;background:linear-gradient(135deg,#133644,#1D4D5E);color:#FFFFFF;display:flex;align-items:center;gap:18px;">
      <div style="width:58px;height:58px;border-radius:18px;background:rgba(255,255,255,0.16);display:flex;align-items:center;justify-content:center;font-size:28px;">🔒</div>
      <div>
        <div style="font-size:22px;font-weight:700;">{tr['priv_title']}</div>
        <div style="font-size:18px;opacity:0.86;margin-top:4px;">{tr['priv_sub']}</div>
      </div>
    </div>
    """


def feature_graphic_html(tr: dict) -> str:
    return f"""<!DOCTYPE html>
<html><head><meta charset="utf-8"><style>
{BASE_CSS}
body {{
  width: 1024px;
  height: 500px;
  background: linear-gradient(135deg, #3D9DAC 0%, #58BECA 48%, #DFF3F6 100%);
  position: relative;
  display: flex;
  align-items: center;
  padding: 0 58px;
  gap: 44px;
}}
.orb1 {{
  position: absolute; width: 420px; height: 420px; border-radius: 50%;
  background: rgba(255,255,255,0.14); top: -150px; left: -120px;
}}
.orb2 {{
  position: absolute; width: 520px; height: 520px; border-radius: 50%;
  background: rgba(255,255,255,0.22); bottom: -210px; right: -100px;
}}
.left {{
  position: relative; z-index: 2;
  flex: 1;
  color: #FFFFFF;
}}
.logo-row {{
  display: flex; align-items: center; gap: 18px; margin-bottom: 22px;
}}
.logo-row svg {{
  width: 78px; height: 78px;
  filter: drop-shadow(0 8px 18px rgba(13,45,58,0.2));
}}
.app-name {{
  font-size: 62px; font-weight: 700; letter-spacing: -1.5px; color: #FFFFFF;
}}
.tagline {{
  font-size: 30px; font-weight: 700; line-height: 1.22; color: #FFFFFF;
  margin-bottom: 22px;
  text-shadow: 0 2px 10px rgba(13,45,58,0.12);
}}
.pills {{
  display: flex; flex-wrap: wrap; gap: 10px;
}}
.pill {{
  background: rgba(255,255,255,0.22);
  border: 1px solid rgba(255,255,255,0.34);
  color: #FFFFFF;
  padding: 8px 16px;
  border-radius: 999px;
  font-size: 17px; font-weight: 600;
}}
.right {{
  position: relative; z-index: 2;
  width: 310px; height: 430px;
  margin-top: 70px;
  background: #1B242B;
  border-radius: 36px 36px 0 0;
  padding: 12px 12px 0;
  box-shadow: 0 24px 60px rgba(13,45,58,0.28);
}}
.mini-screen {{
  width: 100%; height: 100%;
  background: #F4F8F9;
  border-radius: 26px 26px 0 0;
  overflow: hidden;
}}
.mini-bar {{
  background: #47A9B8; color: #FFFFFF;
  padding: 16px 20px; font-size: 20px; font-weight: 700;
}}
.mini-body {{
  padding: 14px; display: flex; flex-direction: column; gap: 10px;
}}
.mini-hero {{
  background: linear-gradient(135deg,#47A9B8,#338A99);
  border-radius: 16px; padding: 14px; color: #FFFFFF;
}}
.mini-grid {{
  display: grid; grid-template-columns: 1fr 1fr; gap: 10px;
}}
.mini-tile {{
  background: #FFFFFF; border-radius: 14px; padding: 12px;
  box-shadow: 0 2px 8px rgba(15,43,56,0.06);
}}
</style></head><body>
  <div class="orb1"></div>
  <div class="orb2"></div>
  <div class="left">
    <div class="logo-row">{LOGO_SVG}<div class="app-name">Ritme</div></div>
    <div class="tagline">{tr['fg_tagline']}</div>
    <div class="pills">
      {''.join(f'<div class="pill">{p}</div>' for p in tr['fg_pills'])}
    </div>
  </div>
  <div class="right">
    <div class="mini-screen">
      <div class="mini-bar">Ritme</div>
      <div class="mini-body">
        <div class="mini-hero">
          <div style="font-size:17px;font-weight:700;">{tr['greet']}</div>
          <div style="font-size:12px;opacity:0.88;margin-top:2px;">{tr['date']}</div>
          <div style="margin-top:10px;font-size:12px;font-weight:600;">☀️ 07:45  •  🌙 23:00</div>
        </div>
        <div class="mini-grid">
          <div class="mini-tile" style="border-left:4px solid #D98A54;">
            <div style="font-size:13px;font-weight:700;color:#14303D;">{tr['t_mood']}</div>
            <div style="font-size:11px;color:#2E8E66;font-weight:700;margin-top:6px;">✓ {tr['logged']}</div>
          </div>
          <div class="mini-tile" style="border-left:4px solid #47A9B8;">
            <div style="font-size:13px;font-weight:700;color:#14303D;">{tr['t_sleep']}</div>
            <div style="font-size:11px;color:#2E8E66;font-weight:700;margin-top:6px;">✓ {tr['sleep_val']}</div>
          </div>
          <div class="mini-tile" style="border-left:4px solid #8A76C6;">
            <div style="font-size:13px;font-weight:700;color:#14303D;">{tr['t_med']}</div>
            <div style="font-size:11px;color:#2E8E66;font-weight:700;margin-top:6px;">✓ 2/2</div>
          </div>
          <div class="mini-tile" style="border-left:4px solid #5EA87C;">
            <div style="font-size:13px;font-weight:700;color:#14303D;">{tr['t_srt']}</div>
            <div style="font-size:11px;color:#2E8E66;font-weight:700;margin-top:6px;">✓ 86%</div>
          </div>
        </div>
        <div class="mini-tile" style="display:flex;justify-content:space-between;align-items:center;">
          <span style="font-size:12px;font-weight:700;color:#14303D;">🔒 AES-256</span>
          <span style="font-size:11px;font-weight:700;color:#3A96A5;">100% {tr['fg_local']}</span>
        </div>
      </div>
    </div>
  </div>
</body></html>"""


TRANSLATIONS = {
    "nl-NL": {
        "h1": "Jouw ritme in<br>één oogopslag",
        "s1": "Dagelijkse check-in voor stemming, slaap & medicatie",
        "h2": "Volg stemming<br>& energie",
        "s2": "Snel en rustig invullen in de ochtend en avond",
        "h3": "Slimme<br>medicatieplanner",
        "s3": "Herinneringen op tijd met duidelijk innameoverzicht",
        "h4": "Inzicht in patronen,<br>100% privé",
        "s4": "Grafieken, PDF-rapport & AES-256 versleuteling",
        "app_dash": "Ritme",
        "app_mood": "Stemmingscheck",
        "app_med": "Medicatie",
        "app_stats": "Statistieken",
        "greet": "Goedemorgen, Daan",
        "date": "dinsdag 15 september",
        "streak": "12 dagen",
        "wake": "Opstaan",
        "bed": "Naar bed",
        "week": [("Ma", 14, False), ("Di", 15, True), ("Wo", 16, False), ("Do", 17, False), ("Vr", 18, False), ("Za", 19, False), ("Zo", 20, False)],
        "today_header": "Vandaag",
        "t_mood": "Stemming",
        "t_mood_sub": "Stabiel / neutraal",
        "t_sleep": "Slaap",
        "t_sleep_sub": "7u 42m • Goed",
        "t_med": "Medicatie",
        "t_med_sub": "Ochtend & avond",
        "t_srt": "Sociaal ritme",
        "t_srt_sub": "SRT-stabiliteit",
        "logged": "Gelogd",
        "overview": "Overzicht",
        "sleep_avg": "Gemiddelde slaapduur",
        "sleep_val": "7u 42m",
        "sleep_chart_val": "7,7 u",
        "last_7d": "Afgelopen 7 dagen",
        "rhythm_stab": "SRT-ritmescore",
        "rhythm_sub": "Stabiel ritme deze week",
        "step": "Stap 1 van 5",
        "today_pill": "Vandaag",
        "mood_q": "Hoe is je stemming vandaag?",
        "m_high": "Druk / energiek",
        "m_elev": "Licht verhoogd",
        "m_stable": "Stabiel / neutraal",
        "m_mild": "Licht somber",
        "m_low": "Somber / vermoeid",
        "energy": "Energieniveau",
        "e_low": "Laag",
        "e_bal": "In balans",
        "e_high": "Hoog",
        "next_btn": "Volgende stap →",
        "med_today": "Vandaag",
        "med_progress": "2 van 3 ingenomen",
        "taken": "Ingenomen",
        "planned": "21:00",
        "meds": [
            ("08:00 • Ochtend", "Ochtendmedicatie", "1 tablet bij het ontbijt", True, "#47A9B8"),
            ("13:00 • Middag", "Vitamine D3", "1 capsule bij de lunch", True, "#5EA87C"),
            ("21:00 • Avond", "Avondmedicatie", "1 tablet voor het slapen", False, "#8A76C6"),
        ],
        "rem_title": "Betrouwbare herinneringen",
        "rem_sub": "Direct afvinken, overslaan of 15 min snoozen",
        "periods": [("7d", False), ("14d", True), ("30d", False), ("Alles", False)],
        "mood_trend": "Stemmingstrend",
        "stable_tag": "Stabiel",
        "sleep_chart": "Slaapduur per nacht",
        "bar_days": ["Ma", "Di", "Wo", "Do", "Vr", "Za", "Zo"],
        "priv_title": "Lokaal & AES-256 versleuteld",
        "priv_sub": "Geen account • PIN & biometrie • PDF-export",
        "fg_tagline": "Stemming, slaap, medicatie & sociaal ritme — privé op je toestel",
        "fg_pills": ["Stemming & SRT", "Medicatieherinneringen", "PDF-rapport", "AES-256 privé"],
        "fg_local": "lokaal",
    },
    "en-US": {
        "h1": "Your daily rhythm<br>at a glance",
        "s1": "Daily check-ins for mood, sleep & medication",
        "h2": "Track mood<br>& energy",
        "s2": "Quick, calm morning and evening check-ins",
        "h3": "Smart medication<br>planner",
        "s3": "Timely reminders with a clear intake overview",
        "h4": "Clear insights,<br>100% private",
        "s4": "Charts, PDF reports & AES-256 local encryption",
        "app_dash": "Ritme",
        "app_mood": "Mood Check",
        "app_med": "Medication",
        "app_stats": "Statistics",
        "greet": "Good morning, Alex",
        "date": "Tuesday, September 15",
        "streak": "12 days",
        "wake": "Wake",
        "bed": "Bed",
        "week": [("Mon", 14, False), ("Tue", 15, True), ("Wed", 16, False), ("Thu", 17, False), ("Fri", 18, False), ("Sat", 19, False), ("Sun", 20, False)],
        "today_header": "Today",
        "t_mood": "Mood",
        "t_mood_sub": "Stable / balanced",
        "t_sleep": "Sleep",
        "t_sleep_sub": "7h 42m • Good",
        "t_med": "Medication",
        "t_med_sub": "Morning & evening",
        "t_srt": "Social rhythm",
        "t_srt_sub": "SRT stability",
        "logged": "Logged",
        "overview": "Overview",
        "sleep_avg": "Average sleep duration",
        "sleep_val": "7h 42m",
        "sleep_chart_val": "7.7h",
        "last_7d": "Last 7 days",
        "rhythm_stab": "SRT rhythm score",
        "rhythm_sub": "Steady routine this week",
        "step": "Step 1 of 5",
        "today_pill": "Today",
        "mood_q": "How is your mood today?",
        "m_high": "Very active / energized",
        "m_elev": "Slightly elevated",
        "m_stable": "Stable / balanced",
        "m_mild": "Slightly low",
        "m_low": "Low / fatigued",
        "energy": "Energy level",
        "e_low": "Low",
        "e_bal": "Balanced",
        "e_high": "High",
        "next_btn": "Next step →",
        "med_today": "Today",
        "med_progress": "2 of 3 taken",
        "taken": "Taken",
        "planned": "21:00",
        "meds": [
            ("08:00 • Morning", "Morning medication", "1 tablet with breakfast", True, "#47A9B8"),
            ("13:00 • Midday", "Vitamin D3", "1 capsule with lunch", True, "#5EA87C"),
            ("21:00 • Evening", "Evening medication", "1 tablet before sleep", False, "#8A76C6"),
        ],
        "rem_title": "Reliable reminders",
        "rem_sub": "Mark taken, skip, or snooze 15 min from alert",
        "periods": [("7d", False), ("14d", True), ("30d", False), ("All", False)],
        "mood_trend": "Mood trend",
        "stable_tag": "Steady",
        "sleep_chart": "Sleep duration per night",
        "bar_days": ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"],
        "priv_title": "Local & AES-256 encrypted",
        "priv_sub": "No account • PIN & biometrics • PDF export",
        "fg_tagline": "Mood, sleep, medication & social rhythm — private on your device",
        "fg_pills": ["Mood & SRT", "Med reminders", "PDF reports", "AES-256 private"],
        "fg_local": "local",
    },
}


def render_html(html: str, out_png: Path, width: int, height: int) -> None:
    out_png.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile("w", suffix=".html", delete=False, encoding="utf-8") as tmp:
        tmp.write(html)
        tmp_path = Path(tmp.name)
    try:
        subprocess.run(
            [
                "google-chrome",
                "--headless=new",
                "--no-sandbox",
                "--disable-gpu",
                "--hide-scrollbars",
                "--force-device-scale-factor=1",
                f"--window-size={width},{height}",
                f"--screenshot={out_png}",
                f"file://{tmp_path}",
            ],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    finally:
        tmp_path.unlink(missing_ok=True)


def main() -> None:
    for locale, tr in TRANSLATIONS.items():
        img_dir = META_DIR / locale / "images"
        phone_dir = img_dir / "phoneScreenshots"
        screens = [
            ("1_dashboard.png", tr["h1"], tr["s1"], tr["app_dash"], dashboard_body(tr)),
            ("2_mood.png", tr["h2"], tr["s2"], tr["app_mood"], mood_body(tr)),
            ("3_medication.png", tr["h3"], tr["s3"], tr["app_med"], medication_body(tr)),
            ("4_stats_privacy.png", tr["h4"], tr["s4"], tr["app_stats"], stats_privacy_body(tr)),
        ]
        for fname, h, s, title, body in screens:
            out = phone_dir / fname
            render_html(phone_shell_html(h, s, title, body), out, 1080, 1920)
            print(f"OK {out.relative_to(ROOT)}")

        fg_out = img_dir / "featureGraphic.png"
        render_html(feature_graphic_html(tr), fg_out, 1024, 500)
        print(f"OK {fg_out.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
