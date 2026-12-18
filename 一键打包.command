#!/bin/bash
cd "$(dirname "$0")" || exit 1
echo "叶读 LeafRead 一键打包"
echo "===================="
bash scripts/build.sh --unsigned
status=$?
echo
if [ $status -eq 0 ]; then
  echo "打包成功！ipa 位置：build/LeafRead-unsigned.ipa"
else
  echo "打包失败，请把上面的红色报错内容发给开发者。"
fi
echo
echo "按回车键关闭窗口..."
read -r
