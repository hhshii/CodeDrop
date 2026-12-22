#!/usr/bin/env python3
"""Sign each automation in every app language, independently of SMS keywords."""

from __future__ import annotations

from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import json
import plistlib
import subprocess
import sys
import tempfile
import time
import uuid

ROOT = Path(__file__).resolve().parents[1]
SHORTCUTS_SRC = ROOT / "Shortcuts"
APP_DIR = ROOT / "CodeDrop"
OUTPUT = APP_DIR / "ShortcutTemplates"

# Keep in sync with ShortcutVersionCatalog in CodeDrop/ShortcutVersion.swift.
NOTIFICATION_TEMPLATE_VERSION = 2
MESSAGE_TEMPLATE_VERSION = 2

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

RECEIVE_INTENT_DESCRIPTOR = {
    "AppIntentIdentifier": "ReceiveCodeIntent",
    "BundleIdentifier": "app.fawen.codedrop",
    "Name": "CodeDrop",
    "TeamIdentifier": "ZT785TJU38",
}

READ_LOCAL_ONLY_INTENT_DESCRIPTOR = {
    "AppIntentIdentifier": "ReadLocalCopyOnlyIntent",
    "BundleIdentifier": "app.fawen.codedrop",
    "Name": "CodeDrop",
    "TeamIdentifier": "ZT785TJU38",
}

CONFIRM_COPY_INTENT_DESCRIPTOR = {
    "AppIntentIdentifier": "ConfirmShortcutCopyIntent",
    "BundleIdentifier": "app.fawen.codedrop",
    "Name": "CodeDrop",
    "TeamIdentifier": "ZT785TJU38",
}

SOURCE_WORKFLOW_NAMES = {
    "CodeDropNotification": "CodeDrop 通知收码",
    "CodeDropMessages-ar": "CodeDrop رموز التحقق (العربية)",
    "CodeDropMessages-de": "CodeDrop SMS-Codes (Deutsch)",
    "CodeDropMessages-en": "CodeDrop SMS Codes (English)",
    "CodeDropMessages-es": "CodeDrop Códigos SMS (Español)",
    "CodeDropMessages-fr": "CodeDrop Codes SMS (Français)",
    "CodeDropMessages-it": "CodeDrop Codici SMS (Italiano)",
    "CodeDropMessages-ja": "CodeDrop 認証コード（日本語）",
    "CodeDropMessages-ko": "CodeDrop 인증번호 (한국어)",
    "CodeDropMessages-pt": "CodeDrop Códigos SMS (Português)",
    "CodeDropMessages-ru": "CodeDrop SMS-коды (Русский)",
    "CodeDropMessages-zh-Hans": "CodeDrop 短信验证码（简体中文）",
    "CodeDropMessages-zh-Hant": "CodeDrop 簡訊驗證碼（繁體中文）",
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
            "AppIntentDescriptor": RECEIVE_INTENT_DESCRIPTOR,
            "UUID": deterministic_uuid(f"action/{seed}"),
            "templateVersion": MESSAGE_TEMPLATE_VERSION,
            "templateKind": "message",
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


def notification_message_token_string() -> dict:
    """Serialize Title + Subtitle + Body from WFNotificationTrigger."""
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
        "Value": {
            "attachmentsByRange": {
                "{0, 1}": token("Title"),
                "{2, 1}": token("Subtitle"),
                "{4, 1}": token("Body"),
            },
            "string": "\ufffc\n\ufffc\n\ufffc",
        },
        "WFSerializationType": "WFTextTokenString",
    }


def receive_notification_action(seed: str) -> dict:
    """Pass Title + Subtitle + Body so apps like Gmail/Mail (which put the OTP in Subtitle) and internal routes work."""
    return {
        "WFWorkflowActionIdentifier": "app.fawen.codedrop.ReceiveCodeIntent",
        "WFWorkflowActionParameters": {
            "AppIntentDescriptor": RECEIVE_INTENT_DESCRIPTOR,
            "UUID": deterministic_uuid(f"action/{seed}"),
            "templateVersion": NOTIFICATION_TEMPLATE_VERSION,
            "templateKind": "notification",
            "message": notification_message_token_string(),
        },
    }


def confirm_notification_copy_action(seed: str) -> dict:
    """Notify CodeDrop after clipboard write so zero-jump copy requests confirm with a green checkmark."""
    return {
        "WFWorkflowActionIdentifier": "app.fawen.codedrop.ConfirmShortcutCopyIntent",
        "WFWorkflowActionParameters": {
            "AppIntentDescriptor": CONFIRM_COPY_INTENT_DESCRIPTOR,
            "UUID": deterministic_uuid(f"action/confirm-copy/{seed}"),
            "templateVersion": NOTIFICATION_TEMPLATE_VERSION,
            "message": notification_message_token_string(),
        },
    }


def auto_copy_actions(receive_action: dict, seed: str, confirm_action: dict | None = None) -> list[dict]:
    """Append conditional auto-copy actions (45s expiry, respecting localCopyOnly) when ReceiveCodeIntent returns a code."""
    receive_uuid = receive_action["WFWorkflowActionParameters"]["UUID"]
    group_uuid = deterministic_uuid(f"conditional/{seed}")
    local_only_uuid = deterministic_uuid(f"action/read-local-only/{seed}")
    adjust_date_uuid = deterministic_uuid(f"action/adjust-date/{seed}")
    set_clipboard_uuid = deterministic_uuid(f"action/set-clipboard/{seed}")
    end_if_uuid = deterministic_uuid(f"action/end-if/{seed}")

    receive_output_attachment = {
        "Value": {
            "OutputName": "识别验证码短信",
            "OutputUUID": receive_uuid,
            "Type": "ActionOutput",
        },
        "WFSerializationType": "WFTextTokenAttachment",
    }

    if_has_code = {
        "WFWorkflowActionIdentifier": "is.workflow.actions.conditional",
        "WFWorkflowActionParameters": {
            "GroupingIdentifier": group_uuid,
            "WFConditions": {
                "Value": {
                    "WFActionParameterFilterPrefix": 0,
                    "WFActionParameterFilterTemplates": [
                        {
                            "WFCondition": 100,
                            "WFInput": {
                                "Type": "Variable",
                                "Variable": receive_output_attachment,
                            },
                        }
                    ],
                    "WFContentPredicateBoundedDate": False,
                },
                "WFSerializationType": "WFContentPredicateTableTemplate",
            },
            "WFControlFlowMode": 0,
        },
    }

    read_local_only = {
        "WFWorkflowActionIdentifier": "app.fawen.codedrop.ReadLocalCopyOnlyIntent",
        "WFWorkflowActionParameters": {
            "AppIntentDescriptor": READ_LOCAL_ONLY_INTENT_DESCRIPTOR,
            "UUID": local_only_uuid,
        },
    }

    adjust_date = {
        "WFWorkflowActionIdentifier": "is.workflow.actions.adjustdate",
        "WFWorkflowActionParameters": {
            "UUID": adjust_date_uuid,
            "WFAdjustOperation": "Add",
            "WFDate": {
                "Value": {
                    "attachmentsByRange": {
                        "{0, 1}": {
                            "Type": "CurrentDate",
                        }
                    },
                    "string": "\ufffc",
                },
                "WFSerializationType": "WFTextTokenString",
            },
            "WFDuration": {
                "Value": {
                    "Magnitude": "45",
                    "Unit": "sec",
                },
                "WFSerializationType": "WFQuantityFieldValue",
            },
        },
    }

    set_clipboard = {
        "WFWorkflowActionIdentifier": "is.workflow.actions.setclipboard",
        "WFWorkflowActionParameters": {
            "UUID": set_clipboard_uuid,
            "WFExpirationDate": {
                "Value": {
                    "attachmentsByRange": {
                        "{0, 1}": {
                            "OutputName": "Adjusted Date",
                            "OutputUUID": adjust_date_uuid,
                            "Type": "ActionOutput",
                        }
                    },
                    "string": "\ufffc",
                },
                "WFSerializationType": "WFTextTokenString",
            },
            "WFInput": receive_output_attachment,
            "WFLocalOnly": {
                "Value": {
                    "OutputName": "读取验证码复制的仅限本地设置",
                    "OutputUUID": local_only_uuid,
                    "Type": "ActionOutput",
                },
                "WFSerializationType": "WFTextTokenAttachment",
            },
        },
    }

    end_if = {
        "WFWorkflowActionIdentifier": "is.workflow.actions.conditional",
        "WFWorkflowActionParameters": {
            "GroupingIdentifier": group_uuid,
            "UUID": end_if_uuid,
            "WFControlFlowMode": 2,
        },
    }

    actions = [receive_action, if_has_code, read_local_only, adjust_date, set_clipboard]
    if confirm_action is not None:
        actions.append(confirm_action)
    actions.append(end_if)
    return actions


def comment_action(text: str, seed: str) -> dict:
    return {
        "WFWorkflowActionIdentifier": "is.workflow.actions.comment",
        "WFWorkflowActionParameters": {
            "UUID": deterministic_uuid(f"action/comment/{seed}"),
            "WFCommentActionText": text,
        },
    }


def multi_app_notification_trigger(apps: list[dict], seed: str) -> dict:
    return {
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
            "SelectedApps": apps,
        },
        "WFTriggerUUID": deterministic_uuid(seed),
    }


NOTIFICATION_COMMENTS = {
    "zh-Hans": "要同时识别邮件、银行等其他 App 验证码，点上方触发条件中的 App 列表勾选即可（请保留 CodeDrop 以支持免跳转复制与测试）。",
    "zh-Hant": "要同時辨識郵件、銀行等其他 App 驗證碼，點選上方觸發條件中的 App 列表勾選即可（請保留 CodeDrop 以支援免跳轉複製與測試）。",
    "en": "To also detect codes from Mail, Gmail, banking, or other apps, add them in the Apps list above (keep CodeDrop selected for zero-jump copy and testing).",
    "ja": "メールや銀行などの他のアプリの認証コードも検出するには、上のトリガーのアプリ一覧に追加してください（テストとアプリを開かずにコピーするため CodeDrop は残してください）。",
    "ko": "메일, 은행 등 다른 앱의 인증 코드도 감지하려면 위 트리거의 앱 목록에서 추가하세요(테스트 및 앱 전환 없는 복사를 위해 CodeDrop은 유지하세요).",
    "fr": "Pour détecter aussi les codes de Mail, Gmail ou des apps bancaires, ajoutez-les dans la liste d’apps ci-dessus (gardez CodeDrop sélectionné pour le test et la copie sans quitter l’app).",
    "de": "Um auch Codes aus Mail, Gmail oder Banking-Apps zu erkennen, füge sie oben in der App-Liste hinzu (behalte CodeDrop für Test und direktes Kopieren ausgewählt).",
    "es": "Para detectar también códigos de Mail, Gmail o apps bancarias, añádelas en la lista de apps de arriba (mantén CodeDrop seleccionado para pruebas y copia sin cambiar de app).",
    "it": "Per rilevare anche i codici da Mail, Gmail o app bancarie, aggiungile nell’elenco app qui sopra (mantieni selezionata CodeDrop per test e copia senza cambiare app).",
    "pt": "Para detectar também códigos do Mail, Gmail ou apps bancários, adicione-os na lista de apps acima (mantenha o CodeDrop selecionado para testes e cópia sem sair do app).",
    "ru": "Чтобы распознавать коды из Почты, Gmail и банковских приложений, добавьте их в список приложений выше (оставьте CodeDrop для теста и копирования без переключения).",
    "ar": "لاكتشاف الرموز أيضًا من البريد أو التطبيقات البنكية، أضفها في قائمة التطبيقات أعلاه (أبقِ CodeDrop محددًا للاختبار والنسخ دون مغادرة التطبيق).",
}


def build_notification_workflow(language: str = "zh-Hans") -> dict:
    # Single multi-app WFNotificationTrigger covering Messages + CodeDrop (1 automation, 1 switch).
    # Users can add Mail, Gmail, Outlook, banking apps directly into this same trigger's App list.
    triggers = [
        multi_app_notification_trigger(
            [
                {
                    "BundleIdentifier": "com.apple.MobileSMS",
                    "Name": "Messages",
                    "TeamIdentifier": "0000000000",
                },
                {
                    "BundleIdentifier": "app.fawen.codedrop",
                    "Name": "CodeDrop",
                    "TeamIdentifier": "ZT785TJU38",
                },
            ],
            "trigger/notification-unified",
        )
    ]
    note = comment_action(
        NOTIFICATION_COMMENTS.get(language, NOTIFICATION_COMMENTS["en"]),
        "notification-messages",
    )
    action = receive_notification_action("notification-messages")
    confirm = confirm_notification_copy_action("notification-messages")
    return base_workflow([note] + auto_copy_actions(action, "notification-messages", confirm_action=confirm), triggers)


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
    seed = f"message/{lang_code}"
    action = receive_code_action("WFMessageTrigger", "Content", seed)
    return base_workflow(auto_copy_actions(action, seed), triggers)


def sign_template(job):
    path, payload = job
    path.parent.mkdir(parents=True, exist_ok=True)
    binary = plistlib.dumps(payload, fmt=plistlib.FMT_BINARY)
    last_error = None
    for attempt in range(4):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "input.shortcut"
            source.write_bytes(binary)
            signed = Path(directory) / "signed.shortcut"
            result = subprocess.run(
                ["shortcuts", "sign", "--mode", "anyone", "--input", str(source), "--output", str(signed)],
                capture_output=True,
                text=True,
            )
            if result.returncode == 0 and signed.exists() and signed.stat().st_size > 0:
                path.write_bytes(signed.read_bytes())
                return
            last_error = RuntimeError(
                f"shortcuts sign failed for {path} (attempt {attempt + 1}): rc={result.returncode} {result.stderr.strip()}"
            )
        time.sleep(1.5 * (attempt + 1))
    raise last_error


def main() -> None:
    only_stems = set(sys.argv[1:]) if len(sys.argv) > 1 else None
    generated_templates = {"CodeDropNotification": build_notification_workflow()}
    for lang_code, keywords in LANGUAGE_PACKS:
        generated_templates[f"CodeDropMessages-{lang_code}"] = build_message_workflow(lang_code, keywords)

    # Keep source plists under Shortcuts/ and top-level CodeDrop/*.shortcut in sync.
    jobs = []
    for stem, template in generated_templates.items():
        if only_stems and stem not in only_stems:
            continue
        named_payload = dict(template, WFWorkflowName=SOURCE_WORKFLOW_NAMES[stem])
        (SHORTCUTS_SRC / f"{stem}.plist").write_bytes(plistlib.dumps(named_payload, fmt=plistlib.FMT_XML))
        jobs.append((APP_DIR / f"{stem}.shortcut", named_payload))

    templates = dict(generated_templates)
    for stem in ("CodeDropBackgroundCopy", "CodeDropExpiry"):
        templates[stem] = plistlib.loads((SHORTCUTS_SRC / f"{stem}.plist").read_bytes())

    for language, (receive, copy, expiry) in TITLES.items():
        for stem, template in templates.items():
            if only_stems and stem not in only_stems:
                continue
            title = {"CodeDropBackgroundCopy": copy, "CodeDropExpiry": expiry}.get(stem, receive)
            path = OUTPUT / language / stem / f"{title}.shortcut"
            localized_template = build_notification_workflow(language) if stem == "CodeDropNotification" else template
            jobs.append((path, dict(localized_template, WFWorkflowName=title)))
    with ThreadPoolExecutor(max_workers=8) as executor:
        for _ in executor.map(sign_template, jobs):
            pass
    (OUTPUT / "Titles.json").write_text(json.dumps(TITLES, ensure_ascii=False, indent=2))
    (OUTPUT / "Manifest.json").write_text(
        json.dumps(
            {
                "notification": NOTIFICATION_TEMPLATE_VERSION,
                "message": MESSAGE_TEMPLATE_VERSION,
            },
            indent=2,
        )
        + "\n"
    )
    print(f"Signed {len(jobs)} templates")


if __name__ == "__main__":
    main()
