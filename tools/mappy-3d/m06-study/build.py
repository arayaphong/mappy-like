"""Build the self-contained pose player. Optionally export a silent 60 fps MP4."""
import argparse
import base64
from pathlib import Path
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[2] / 'build/web-preview/m06-2d'
FPS = 60
SECONDS = 4.8675


def movie(source, target):
    from playwright.sync_api import sync_playwright

    with sync_playwright() as pw, tempfile.TemporaryDirectory(dir=OUT) as work:
        browser = pw.chromium.launch(executable_path=shutil.which('chromium'), args=['--disable-gpu'])
        page = browser.new_page()
        page.set_content('<canvas id="frame" width="1080" height="1080"></canvas>')
        page.add_script_tag(content=source)
        temp = Path(work) / target.name
        cmd = ['ffmpeg', '-hide_banner', '-nostdin', '-loglevel', 'error',
               '-framerate', str(FPS), '-f', 'image2pipe', '-vcodec', 'png', '-i', 'pipe:0', '-an',
               '-vf', 'scale=iw:ih:out_color_matrix=bt709:out_range=tv,format=yuv420p',
               '-c:v', 'libx264', '-threads', '4', '-preset', 'veryfast', '-crf', '14',
               '-color_range', 'tv', '-colorspace', 'bt709', '-color_primaries', 'bt709',
               '-color_trc', 'bt709', '-movflags', '+faststart', str(temp)]
        with subprocess.Popen(cmd, stdin=subprocess.PIPE) as encoder:
            for i in range(round(FPS * SECONDS)):
                image = page.evaluate("""t=>{
                    const canvas=document.getElementById('frame')
                    window.drawPose(canvas,t,'paper')
                    return canvas.toDataURL().split(',')[1]
                }""", i / FPS)
                encoder.stdin.write(base64.b64decode(image))
        browser.close()
        if encoder.returncode:
            raise subprocess.CalledProcessError(encoder.returncode, cmd)
        temp.replace(target)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--video', action='store_true', help='Requires Playwright, Chromium and FFmpeg')
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    source = (HERE / 'draw.js').read_text(encoding='utf-8')
    html = (HERE / 'index.html').read_text(encoding='utf-8').replace('/* DRAW */', source)
    if args.video:
        movie(source, OUT / 'Mappy-M06.mp4')
    else:
        html = html.replace('id="video"', 'id="video" hidden')
    (OUT / 'index.html').write_text(html, encoding='utf-8')
    print(OUT / 'index.html')


if __name__ == '__main__':
    main()
