#!/usr/bin/env python3
"""Generate and sign CodeDrop Shortcuts automation templates.

Produces:
1. CodeDropNotification.shortcut — single WFNotificationTrigger for Messages
   (language-agnostic; CodeDrop's on-device parser handles 30+ languages).
2. Per-language CodeDropMessages-<lang>.shortcut — compact WFMessageTrigger
   templates containing only the core keywords for that language.
"""

from pathlib import Path
import plistlib
import subprocess
import tempfile
import uuid

ROOT = Path(__file__).resolve().parents[1]
SHORTCUTS_SRC = ROOT / "Shortcuts"
APP_DIR = ROOT / "CodeDrop"

APP_INTENT_DESCRIPTOR = {
    "AppIntentIdentifier": "ReceiveCodeIntent",
    "BundleIdentifier": "app.fawen.codedrop",
    "Name": "CodeDrop",
    "TeamIdentifier": "ZT785TJU38",
}

LANGUAGE_PACKS = [
    (
        "zh-Hans",
        "CodeDrop 短信验证码（简体中文）",
        ["验证码", "校验码", "动态码", "认证码", "动态口令", "安全码", "确认码", "OTP", "code"],
    ),
    (
        "zh-Hant",
        "CodeDrop 簡訊驗證碼（繁體中文）",
        ["驗證碼", "認證碼", "校驗碼", "動態碼", "確認碼", "安全碼", "動態口令", "OTP", "code"],
    ),
    (
        "en",
        "CodeDrop SMS Codes (English)",
        ["code", "OTP", "one-time", "to verify", "to sign in", "2FA", "passcode"],
    ),
    (
        "ja",
        "CodeDrop 認証コード（日本語）",
        ["認証", "コード", "確認番号", "ワンタイム", "OTP", "code"],
    ),
    (
        "ko",
        "CodeDrop 인증번호 (한국어)",
        ["인증", "보안 코드", "확인번호", "일회용", "OTP", "code"],
    ),
    (
        "fr",
        "CodeDrop Codes SMS (Français)",
        ["code", "vérification", "sécurité", "OTP", "usage unique"],
    ),
    (
        "de",
        "CodeDrop SMS-Codes (Deutsch)",
        ["Code", "Bestätigungscode", "Sicherheitscode", "Einmalcode", "OTP"],
    ),
    (
        "es",
        "CodeDrop Códigos SMS (Español)",
        ["código", "verificación", "seguridad", "OTP", "code"],
    ),
    (
        "it",
        "CodeDrop Codici SMS (Italiano)",
        ["codice", "verifica", "sicurezza", "OTP", "code"],
    ),
    (
        "pt",
        "CodeDrop Códigos SMS (Português)",
        ["código", "verificação", "segurança", "OTP", "code"],
    ),
    (
        "ru",
        "CodeDrop SMS-коды (Русский)",
        ["код", "подтверждения", "безопасности", "OTP", "code"],
    ),
    (
        "ar",
        "CodeDrop رموز التحقق (العربية)",
        ["رمز", "كود", "التحقق", "OTP", "code"],
    ),
]


def deterministic_uuid(seed: str) -> str:
    return str(uuid.uuid5(uuid.NAMESPACE_URL, f"app.fawen.codedrop/shortcut/{seed}")).upper()


def base_workflow(name: str, actions: list, triggers: list) -> dict:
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
        "WFWorkflowName": name,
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
    return base_workflow("CodeDrop 通知收码", [action], [trigger])


def build_message_workflow(lang_code: str, name: str, keywords: list[str]) -> dict:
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
    return base_workflow(name, [action], triggers)


def write_and_sign(stem: str, payload: dict) -> None:
    plist_path = SHORTCUTS_SRC / f"{stem}.plist"
    signed_path = APP_DIR / f"{stem}.shortcut"
    with plist_path.open("wb") as f:
        plistlib.dump(payload, f, fmt=plistlib.FMT_XML, sort_keys=True)

    with tempfile.NamedTemporaryFile(suffix=".shortcut") as tmp:
        subprocess.run(
            ["plutil", "-convert", "binary1", "-o", tmp.name, str(plist_path)],
            check=True,
        )
        subprocess.run(
            ["shortcuts", "sign", "--mode", "anyone", "--input", tmp.name, "--output", str(signed_path)],
            check=True,
        )
    print(f"Signed {signed_path.relative_to(ROOT)} ({len(payload['WFWorkflowTriggers'])} trigger(s))")


def main() -> None:
    write_and_sign("CodeDropNotification", build_notification_workflow())
    for lang_code, name, keywords in LANGUAGE_PACKS:
        write_and_sign(f"CodeDropMessages-{lang_code}", build_message_workflow(lang_code, name, keywords))


if __name__ == "__main__":
    main()
