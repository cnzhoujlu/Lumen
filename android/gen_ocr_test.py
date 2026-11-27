from PIL import Image, ImageDraw, ImageFont
from pathlib import Path

font_path = r"C:\Windows\Fonts\msyh.ttc"
title_font = ImageFont.truetype(font_path, 46)
body_font = ImageFont.truetype(font_path, 36)
small_font = ImageFont.truetype(font_path, 30)

img = Image.new("RGB", (1080, 1500), "white")
d = ImageDraw.Draw(img)
d.rectangle([0, 0, 1080, 120], fill=(242, 246, 255))
d.text((40, 36), "学习通", font=title_font, fill=(31, 78, 216))
d.text((40, 170), "作业详情", font=title_font, fill=(26, 26, 26))
d.text((40, 300), "作业名称", font=small_font, fill=(117, 117, 117))
d.text((40, 350), "第三章习题", font=body_font, fill=(26, 26, 26))
d.text((40, 460), "课程", font=small_font, fill=(117, 117, 117))
d.text((40, 510), "高等数学", font=body_font, fill=(26, 26, 26))
d.text((40, 620), "截止时间", font=small_font, fill=(117, 117, 117))
d.text((40, 670), "2026-11-29 23:59", font=body_font, fill=(26, 26, 26))
d.text((40, 780), "剩余 2天 03:20:10", font=body_font, fill=(201, 55, 55))
d.text((40, 940), "作业要求：完成课后习题并提交。", font=small_font, fill=(60, 60, 60))
d.text((40, 1000), "附件：第三章习题.pdf", font=small_font, fill=(60, 60, 60))
out = Path(r"C:\Users\zhouc\AndroidStudioProjects\Lumen\screenshots\ocr_test_assignment.png")
img.save(out)
print(out)
