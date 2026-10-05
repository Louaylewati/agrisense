import statistics
import time

import torch
import torch.nn as nn
from torchvision import models

torch.manual_seed(0)

BATCH = 32
N_TRAIN = 1322
BATCHES = -(-N_TRAIN // BATCH)


def build(name, num_classes=3, dropout=0.3):
    if name == "resnet34":
        net = models.resnet34(weights=models.ResNet34_Weights.IMAGENET1K_V1)
        net.fc = nn.Sequential(nn.Dropout(dropout), nn.Linear(net.fc.in_features, num_classes))
    elif name == "efficientnet_b0":
        net = models.efficientnet_b0(weights=models.EfficientNet_B0_Weights.IMAGENET1K_V1)
        net.classifier = nn.Sequential(nn.Dropout(dropout), nn.Linear(net.classifier[-1].in_features, num_classes))
    elif name == "mobilenet_v2":
        net = models.mobilenet_v2(weights=models.MobileNet_V2_Weights.IMAGENET1K_V1)
        net.classifier = nn.Sequential(nn.Dropout(dropout), nn.Linear(net.classifier[-1].in_features, num_classes))
    return net


def run(net, threads, channels_last, warmup=2, iters=5):
    torch.set_num_threads(threads)
    if channels_last:
        net = net.to(memory_format=torch.channels_last)
    net.train()
    x = torch.randn(BATCH, 3, 128, 128)
    if channels_last:
        x = x.to(memory_format=torch.channels_last)
    y = torch.randint(0, 3, (BATCH,))
    opt = torch.optim.AdamW([p for p in net.parameters() if p.requires_grad], lr=1e-3)
    crit = nn.CrossEntropyLoss()
    for _ in range(warmup):
        opt.zero_grad(); crit(net(x), y).backward(); opt.step()
    ts = []
    for _ in range(iters):
        t0 = time.perf_counter()
        opt.zero_grad(); crit(net(x), y).backward(); opt.step()
        ts.append(time.perf_counter() - t0)
    return statistics.median(ts)


print("efficientnet_b0 @128 full fine-tune -- threads x channels_last grid")
print(f"{'threads':>8s}{'channels_last':>15s}{'s/batch':>10s}{'s/epoch':>10s}{'min/30ep':>10s}")
print("-" * 53)
best = None
for threads in [2, 3, 4, 5, 6, 8]:
    for cl in [False, True]:
        net = build("efficientnet_b0")
        s = run(net, threads, cl)
        per_epoch = s * BATCHES
        row = (per_epoch * 30 / 60, threads, cl, s, per_epoch)
        if best is None or row[0] < best[0]:
            best = row
        print(f"{threads:>8d}{str(cl):>15s}{s:>10.3f}{per_epoch:>10.1f}{per_epoch * 30 / 60:>10.1f}")

print(f"\nBEST: threads={best[1]} channels_last={best[2]} -> {best[3]:.3f}s/batch, "
      f"{best[4]:.1f}s/epoch, {best[0]:.1f} min for 30 epochs")

print("\nper-backbone cost at the winning setting (30 epochs, full fine-tune)")
print(f"{'backbone':16s}{'size':>6s}{'s/batch':>10s}{'s/epoch':>10s}{'min/30ep':>10s}{'5-fold (h)':>13s}")
print("-" * 65)
for name in ["efficientnet_b0", "mobilenet_v2", "resnet34"]:
    for size in [128]:
        net = build(name)
        s = run(net, best[1], best[2])
        pe = s * BATCHES
        print(f"{name:16s}{size:>6d}{s:>10.3f}{pe:>10.1f}{pe * 30 / 60:>10.1f}{pe * 30 * 5 / 3600:>12.1f}")

print("\nimage-size sweep (efficientnet_b0, full, winning threads)")
for size in [96, 112, 128, 160, 192, 224]:
    net = build("efficientnet_b0")
    torch.set_num_threads(best[1])
    if best[2]:
        net = net.to(memory_format=torch.channels_last)
    net.train()
    x = torch.randn(BATCH, 3, size, size)
    if best[2]:
        x = x.to(memory_format=torch.channels_last)
    y = torch.randint(0, 3, (BATCH,))
    opt = torch.optim.AdamW(net.parameters(), lr=1e-3)
    crit = nn.CrossEntropyLoss()
    for _ in range(2):
        opt.zero_grad(); crit(net(x), y).backward(); opt.step()
    ts = []
    for _ in range(4):
        t0 = time.perf_counter()
        opt.zero_grad(); crit(net(x), y).backward(); opt.step()
        ts.append(time.perf_counter() - t0)
    s = statistics.median(ts)
    pe = s * BATCHES
    print(f"  {size:3d}px: {s:6.3f}s/batch -> {pe:6.1f}s/epoch -> {pe * 30 / 60:5.1f} min/30ep")

print("\nfrozen linear-probe cost (head only, 128px)")
print(f"{'backbone':16s}{'s/batch':>10s}{'s/epoch':>10s}{'min/30ep':>10s}")
print("-" * 46)
for name in ["efficientnet_b0", "mobilenet_v2", "resnet34"]:
    net = build(name)
    for p in net.parameters():
        p.requires_grad = False
    for m in net.modules():
        if isinstance(m, nn.BatchNorm2d):
            m.eval()
            for p in m.parameters():
                p.requires_grad = False
    head = net.classifier if hasattr(net, "classifier") else net.fc
    for p in head.parameters():
        p.requires_grad = True
    s = run(net, best[1], best[2])
    pe = s * BATCHES
    print(f"{name:16s}{s:>10.3f}{pe:>10.1f}{pe * 30 / 60:>10.1f}")

import json, os
os.makedirs("results", exist_ok=True)
with open("results/cpu_benchmark.json", "w", encoding="utf-8") as f:
    json.dump({
        "note": "s_per_epoch for 1322 train images, batch 32; min_30ep = minutes for 30 epochs",
        "batch_size": BATCH, "n_train": N_TRAIN, "batches_per_epoch": BATCHES,
        "best_threads": best[1], "best_channels_last": best[2],
    }, f, indent=2)
print("\nwrote results/cpu_benchmark.json")