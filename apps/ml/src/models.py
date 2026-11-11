"""Model definitions."""
from __future__ import annotations

import torch
import torch.nn as nn
from torchvision import models

from . import CLASSES

ARCHITECTURES = {}


def _resnet34(num_classes: int, dropout: float, pretrained: bool):
    net = models.resnet34(weights=models.ResNet34_Weights.IMAGENET1K_V1 if pretrained else None)
    head = nn.Sequential(nn.Dropout(dropout), nn.Linear(net.fc.in_features, num_classes))
    net.fc = nn.Identity()
    return net, head, ("layer4",)


def _efficientnet_b0(num_classes: int, dropout: float, pretrained: bool):
    net = models.efficientnet_b0(weights=models.EfficientNet_B0_Weights.IMAGENET1K_V1 if pretrained else None)
    head = nn.Sequential(nn.Dropout(dropout), nn.Linear(net.classifier[-1].in_features, num_classes))
    net.classifier = nn.Identity()
    return net, head, ("features.7", "features.8")


def _mobilenet_v2(num_classes: int, dropout: float, pretrained: bool):
    net = models.mobilenet_v2(weights=models.MobileNet_V2_Weights.IMAGENET1K_V1 if pretrained else None)
    head = nn.Sequential(nn.Dropout(dropout), nn.Linear(net.classifier[-1].in_features, num_classes))
    net.classifier = nn.Identity()
    return net, head, ("features.16", "features.17")


ARCHITECTURES["resnet34"] = _resnet34
ARCHITECTURES["efficientnet_b0"] = _efficientnet_b0
ARCHITECTURES["mobilenet_v2"] = _mobilenet_v2

UNFREEZE_MODES = ("none", "last_stage", "all")


class LeafClassifier(nn.Module):
    def __init__(self, backbone: nn.Module, head: nn.Module, freeze_bn: bool) -> None:
        super().__init__()
        self.backbone = backbone
        self.head = head
        self.freeze_bn = freeze_bn

    def forward(self, x: torch.Tensor) -> torch.Tensor:
        return self.head(self.backbone(x))

    def train(self, mode: bool = True) -> "LeafClassifier":
        super().train(mode)
        if self.freeze_bn and mode:
            for module in self.backbone.modules():
                if isinstance(module, nn.modules.batchnorm._BatchNorm):
                    module.eval()
        return self


def _resolve_module(model: nn.Module, dotted: str) -> nn.Module | None:
    target = model
    for part in dotted.split("."):
        if part.isdigit():
            target = target[int(part)]
        else:
            target = getattr(target, part, None)
            if target is None:
                return None
    return target


def _set_requires_grad(modules: list[nn.Module], flag: bool) -> None:
    for module in modules:
        for p in module.parameters():
            p.requires_grad = flag


def create_model(
    arch: str,
    num_classes: int = len(CLASSES),
    dropout: float = 0.3,
    unfreeze: str = "last_stage",
    pretrained: bool = True,
) -> LeafClassifier:
    """Build a classifier.

    pretrained=True starts the backbone from ImageNet weights (downloaded once by torchvision):
    what training needs. pretrained=False builds the same network with random weights and
    no network access: what inference needs, since a trained checkpoint replaces every weight.
    """
    if arch not in ARCHITECTURES:
        raise ValueError(f"unknown arch '{arch}'. Available: {sorted(ARCHITECTURES)}")
    if unfreeze not in UNFREEZE_MODES:
        raise ValueError(f"unknown unfreeze '{unfreeze}'. Available: {list(UNFREEZE_MODES)}")

    backbone, head, stage_dotted = ARCHITECTURES[arch](num_classes, dropout, pretrained)
    if unfreeze == "all":
        _set_requires_grad([backbone, head], True)
        freeze_bn = False
    elif unfreeze == "last_stage":
        _set_requires_grad([backbone], False)
        for dotted in stage_dotted:
            module = _resolve_module(backbone, dotted)
            if module is not None:
                _set_requires_grad([module], True)
        _set_requires_grad([head], True)
        freeze_bn = True
    else:
        _set_requires_grad([backbone], False)
        _set_requires_grad([head], True)
        freeze_bn = True
    return LeafClassifier(backbone=backbone, head=head, freeze_bn=freeze_bn)


def split_param_groups(model: LeafClassifier) -> tuple[list[nn.Parameter], list[nn.Parameter]]:
    head = list(model.head.parameters())
    backbone = [p for p in model.backbone.parameters() if p.requires_grad]
    return head, backbone


def describe(model: LeafClassifier) -> dict:
    total = sum(p.numel() for p in model.parameters())
    head, backbone = split_param_groups(model)
    return {
        "total_params": total,
        "total_params_m": round(total / 1e6, 3),
        "head_params": sum(p.numel() for p in head),
        "backbone_trainable_params": sum(p.numel() for p in backbone),
        "freeze_bn": model.freeze_bn,
    }
