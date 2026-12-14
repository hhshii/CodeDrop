#!/usr/bin/env python3
"""Sign each automation in every app language, independently of SMS keywords."""

from pathlib import Path
import json
import plistlib
import subprocess
import tempfile
import uuid

ROOT = Path(__file__).resolve().parents[1]
SHORTCUTS_SRC = ROOT / "Shortcuts"
APP_DIR = ROOT / "CodeDrop"
OUTPUT = APP_DIR / "ShortcutTemplates"

TITLES = {
    "zh-Hans": ("验证码自动识别", "验证码复制", "验证码到期收起"),
    "zh-Hant": ("驗證碼自動辨識", "驗證碼複製", "驗證碼到期收起"),
    "en": ("Auto-Detect Verification Codes", "Copy Verification Code", "Dismiss Expired Verification Code"),
    "ja": ("認証コードを自動検出", "認証コードをコピー", "期限切れの認証コードを非表示"),
    "ko": ("인증 코드 자동 감지", "인증 코드 복사", "만료된 인증 코드 숨기기"),
    "fr": ("Détecter automatiquement les codes de vérification", "Copier le code de vérification", "Masquer le code de vérification expiré"),
    "de": ("Bestätigungscodes automatisch erkennen", "Bestätigungscode kopieren", "Abgelaufenen Bestätigungscode ausblenden"),
    "es": ("Detectar códigos de verificación automáticamente", "Copiar código de verificación", "Ocultar código de verificación caducado"),
    "it": ("Rileva automaticamente i codici di verifica", "Copia codice di verifica", "Nascondi codice di verifica scaduto"),
    "pt": ("Detectar códigos de verificação automaticamente", "Copiar código de verificação", "Ocultar código de verificação expirado"),
    "ru": ("Автораспознавание кодов подтверждения", "Скопировать код подтверждения", "Скрыть просроченный код подтверждения"),
    "ar": ("اكتشاف رموز التحقق تلقائيًا", "نسخ رمز التحقق", "إخفاء رمز التحقق منتهي الصلاحية"),
}

APP_INTENT_DESCRIPTOR = {
    "AppIntentIdentifier": "ReceiveCodeIntent",
    "BundleIdentifier": "app.fawen.codedrop",
    "Name": "CodeDrop",
    "TeamIdentifier": "ZT785TJU38",
}

LANGUAGE_PACKS = [
    (
        "zh-Hans",
        ["验证码", "校验码", "动态码", "认证码", "动态口令", "安全码", "确认码", "OTP", "code"],
    ),
    (
        "zh-Hant",
        ["驗證碼", "認證碼", "校驗碼", "動態碼", "確認碼", "安全碼", "動態口令", "OTP", "code"],
    ),
    (
        "en",
        ["code", "OTP", "one-time", "to verify", "to sign in", "2FA", "passcode"],
    ),
    (
        "ja",
        ["認証", "コード", "確認番号", "ワンタイム", "OTP", "code"],
    ),
    (
        "ko",
        ["인증", "보안 코드", "확인번호", "일회용", "OTP", "code"],
    ),
    (
        "fr",
        ["code", "vérification", "sécurité", "OTP", "usage unique"],
    ),
    (
        "de",
        ["Code", "Bestätigungscode", "Sicherheitscode", "Einmalcode", "OTP"],
    ),
    (
        "es",
        ["código", "verificación", "seguridad", "OTP", "code"],
    ),
    (
        "it",
        ["codice", "verifica", "sicurezza", "OTP", "code"],
    ),
    (
        "pt",
        ["código", "verificação", "segurança", "OTP", "code"],
    ),
    (
        "ru",
        ["код", "подтверждения", "безопасности", "OTP", "code"],
    ),
    (
        "ar",
        ["رمز", "كود", "التحقق", "OTP", "code"],
    ),
]


def deterministic_uuid(seed: str) -> str:
    return str(uuid.uuid5(uuid.NAMESPACE_URL, f"app.fawen.codedrop/shortcut/{seed}")).upper()


def base_workflow(actions: list, triggers: list) -> dict:
    return {
        "WFQuickActionSurfaces": [],
        "WFWorkflowActions": actions,
        "WFWorkflowClientVersion": "5203.0.1",
        "WFWorkflowHasOutputFallback": False,
        "WFWorkflowHasShortcutInputVariables": False,
        "WFWorkflowIcon": {
            "WFWorkflowIconGlyphNumber": 61440,
            "WFWorkflowIconStartColor": 463140863,
        },
        "WFWorkflowImportQuestions": [],
        "WFWorkflowInputContentItemClasses": [],
        "WFWorkflowMinimumClientVersion": 900,
        "WFWorkflowMinimumClientVersionString": "900",
        "WFWorkflowOutputContentItemClasses": [],
        "WFWorkflowTriggers": triggers,
        "WFWorkflowTypes": [],
    }


def receive_code_action(trigger_identifier: str, property_name: str, seed: str) -> dict:
    return {
        "WFWorkflowActionIdentifier": "app.fawen.codedrop.ReceiveCodeIntent",
        "WFWorkflowActionParameters": {
            "AppIntentDescriptor": APP_INTENT_DESCRIPTOR,
            "UUID": deterministic_uuid(f"action/{seed}"),
            "message": {
                "Value": {
                    "attachmentsByRange": {
                        "{0, 1}": {
                            "Aggrandizements": [
                                {
                                    "PropertyName": property_name,
                                    "Type": "WFPropertyVariableAggrandizement",
                                }
                            ],
                            "TriggerIdentifier": trigger_identifier,
                            "Type": "TriggerOutput",
                        }
                    },
                    "string": "\ufffc",
                },
                "WFSerializationType": "WFTextTokenString",
            },
        },
    }


def receive_notification_action(seed: str) -> dict:
    """Pass Title + Subtitle + Body so apps like Gmail/Mail (which put the OTP in Subtitle) work."""
    def token(prop: str) -> dict:
        return {
            "Aggrandizements": [
                {
                    "PropertyName": prop,
                    "Type": "WFPropertyVariableAggrandizement",
                }
            ],
            "TriggerIdentifier": "WFNotificationTrigger",
            "Type": "TriggerOutput",
        }

    return {
        "WFWorkflowActionIdentifier": "app.fawen.codedrop.ReceiveCodeIntent",
        "WFWorkflowActionParameters": {
            "AppIntentDescriptor": APP_INTENT_DESCRIPTOR,
            "UUID": deterministic_uuid(f"action/{seed}"),
            "message": {
                "Value": {
                    "attachmentsByRange": {
                        "{0, 1}": token("Title"),
                        "{2, 1}": token("Subtitle"),
                        "{4, 1}": token("Body"),
                    },
                    "string": "\ufffc\n\ufffc\n\ufffc",
                },
                "WFSerializationType": "WFTextTokenString",
            },
        },
    }


def build_notification_workflow() -> dict:
    trigger = {
        "WFTriggerIdentifier": "WFNotificationTrigger",
        "WFTriggerSerializedParameters": {
            "Conditions": {
                "Value": {
                    "WFActionParameterFilterPrefix": 1,
                    "WFActionParameterFilterTemplates": [],
                    "WFContentPredicateBoundedDate": False,
                },
                "WFSerializationType": "WFContentPredicateTableTemplate",
            },
            "SelectedApps": {
                "BundleIdentifier": "com.apple.MobileSMS",
                "Name": "Messages",
                "TeamIdentifier": "0000000000",
            },
        },
        "WFTriggerUUID": deterministic_uuid("trigger/notification-messages"),
    }
    action = receive_notification_action("notification-messages")
    return base_workflow([action], [trigger])


def build_message_workflow(lang_code: str, keywords: list[str]) -> dict:
    triggers = []
    for word in keywords:
        triggers.append(
            {
                "WFTriggerIdentifier": "WFMessageTrigger",
                "WFTriggerSerializedParameters": {
                    "WFMessageConditions": {
                        "Value": {
                            "WFActionParameterFilterPrefix": 1,
                            "WFActionParameterFilterTemplates": [
                                {
                                    "Operator": 1,
                                    "Property": "Message",
                                    "Removable": False,
                                    "Values": {"Text": word},
                                }
                            ],
                            "WFContentPredicateBoundedDate": False,
                        },
                        "WFSerializationType": "WFContentPredicateTableTemplate",
                    }
                },
                "WFTriggerUUID": deterministic_uuid(f"trigger/message/{lang_code}/{word}"),
            }
        )
    action = receive_code_action("WFMessageTrigger", "Content", f"message/{lang_code}")
    return base_workflow([action], triggers)


def sign_template(job):
    path, payload = job
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as directory:
        source = Path(directory) / "input.shortcut"
        source.write_bytes(plistlib.dumps(payload, fmt=plistlib.FMT_BINARY))
        signed = Path(directory) / "signed.shortcut"
        subprocess.run(
            ["shortcuts", "sign", "--mode", "anyone", "--input", str(source), "--output", str(signed)],
            check=True,
        )
        path.write_bytes(signed.read_bytes())


def main() -> None:
    templates = {"CodeDropNotification": build_notification_workflow()}
    for lang_code, keywords in LANGUAGE_PACKS:
        templates[f"CodeDropMessages-{lang_code}"] = build_message_workflow(lang_code, keywords)
    for stem in ("CodeDropBackgroundCopy", "CodeDropExpiry"):
        templates[stem] = plistlib.loads((SHORTCUTS_SRC / f"{stem}.plist").read_bytes())
    jobs = []
    for language, (receive, copy, expiry) in TITLES.items():
        for stem, template in templates.items():
            title = {"CodeDropBackgroundCopy": copy, "CodeDropExpiry": expiry}.get(stem, receive)
            path = OUTPUT / language / stem / f"{title}.shortcut"
            jobs.append((path, dict(template, WFWorkflowName=title)))
    for job in jobs:
        sign_template(job)
    (OUTPUT / "Titles.json").write_text(json.dumps(TITLES, ensure_ascii=False, indent=2))
    print(f"Signed {len(jobs)} templates")


if __name__ == "__main__":
    main()
