# Submitting to PortMaster

Publishing this repository does not add the game to PortMaster. That takes a pull request to [PortMaster-New](https://github.com/PortsMaster/PortMaster-New), reviewed by its team. Read its [CONTRIBUTING.md](https://github.com/PortsMaster/PortMaster-New/blob/main/CONTRIBUTING.md) first: the rules change, and it is the reference.

1. Replace `ports/pleineffet/screenshot.png` with a capture taken on a real device (640x480, at most 100 KB). The current one comes from the automatic tests, and PortMaster asks for a device capture.
2. Build with your name and post `dist/pleineffet.zip` in the testing channel of the PortMaster Discord.
3. Collect test results. Pull requests without documented testing are not accepted.
4. Copy `dist/submission/ports/pleineffet/` into your fork and open the pull request.

## Test checklist

Tick only what has run on a real device.

- [ ] AmberELEC
- [ ] dArkOS
- [x] muOS (RG34XXSP, 720x480)
- [ ] Knulli
- [ ] ROCKNIX, Libmali
- [ ] ROCKNIX, Panfrost
- [ ] 640x480 (required)
- [ ] 480x320, 720x720, 1280x720 (optional)

## AI assistance

This game and its packaging were written with an AI assistant (Claude). PortMaster asks for this to be stated in the pull request, and asks the submitter to understand and be able to explain the launch script.
