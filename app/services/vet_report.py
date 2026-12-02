import io
from datetime import datetime, timedelta, timezone
from xml.sax.saxutils import escape

from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.platypus import Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle

from app.schemas import AlertOut, CatSummaryResponse

TAIPEI_TZ = timezone(timedelta(hours=8))

INK = colors.HexColor("#0F1F2E")
MUTED = colors.HexColor("#4A6072")
BORDER = colors.HexColor("#DCE4EC")
SURFACE = colors.HexColor("#F6F8F9")
ZEBRA = colors.HexColor("#F8FAFC")
TEAL = colors.HexColor("#0D6E6E")

STATUS_STYLES = {
    "NORMAL": {
        "bg": colors.HexColor("#ECFDF5"),
        "border": colors.HexColor("#A7F3D0"),
        "accent": colors.HexColor("#047857"),
        "label": "NORMAL",
        "summary": "All tracked urinary and hydration metrics are within the 7-day rolling baseline.",
    },
    "WARNING": {
        "bg": colors.HexColor("#FFFBEB"),
        "border": colors.HexColor("#FDE68A"),
        "accent": colors.HexColor("#B45309"),
        "label": "WARNING",
        "summary": "Gradual trend shift detected — review hydration/output trends and monitor closely.",
    },
    "CRITICAL": {
        "bg": colors.HexColor("#FFF1F2"),
        "border": colors.HexColor("#FECDD3"),
        "accent": colors.HexColor("#BE123C"),
        "label": "CRITICAL",
        "summary": "Urgent action recommended — telemetry pattern suggests potential urinary obstruction risk.",
    },
}

FOOTER_DISCLAIMER = (
    "Automated behavioral wellness summary for veterinary consultation support; "
    "not a standalone medical diagnosis."
)


def _format_taipei_ts(dt: datetime | None) -> str:
    if dt is None:
        return "—"
    aware = dt.replace(tzinfo=timezone.utc) if dt.tzinfo is None else dt
    return aware.astimezone(TAIPEI_TZ).strftime("%Y-%m-%d %H:%M")


def _truncate(text: str | None, max_len: int) -> str:
    if not text:
        return "—"
    cleaned = " ".join(text.split())
    if len(cleaned) <= max_len:
        return cleaned
    return cleaned[: max_len - 1].rstrip() + "…"


def _fmt_num(val: float | None, decimals: int = 1, suffix: str = "") -> str:
    if val is None:
        return "—"
    return f"{val:,.{decimals}f}{suffix}"


def _fmt_delta(recent: float | None, baseline: float | None) -> str:
    if recent is None or baseline is None or baseline <= 0:
        return "—"
    pct = ((recent - baseline) / baseline) * 100.0
    sign = "+" if pct > 0 else ""
    return f"{sign}{pct:.1f}%"


def _compute_recent_3d(summary: CatSummaryResponse) -> dict[str, float | None]:
    recent = summary.daily_series[-3:]
    if not recent:
        return {
            "visits": 0.0,
            "duration": None,
            "output": 0.0,
            "water": 0.0,
        }

    n = len(recent)
    visits = sum(d.visit_count for d in recent) / n
    output = sum(d.total_output_g for d in recent) / n
    water = sum(d.total_water_ml for d in recent) / n

    weighted_dur_sum = 0.0
    weighted_visits = 0
    for d in recent:
        if d.avg_duration_sec is not None and d.visit_count > 0:
            weighted_dur_sum += d.avg_duration_sec * d.visit_count
            weighted_visits += d.visit_count

    duration = (weighted_dur_sum / weighted_visits) if weighted_visits > 0 else None
    return {
        "visits": visits,
        "duration": duration,
        "output": output,
        "water": water,
    }


def _draw_footer(canvas, doc) -> None:
    canvas.saveState()
    page_width, _ = A4
    canvas.setStrokeColor(BORDER)
    canvas.setLineWidth(0.6)
    canvas.line(32, 34, page_width - 32, 34)
    canvas.setFont("Helvetica", 7.5)
    canvas.setFillColor(MUTED)
    canvas.drawString(32, 22, FOOTER_DISCLAIMER)
    canvas.drawRightString(page_width - 32, 22, "FelineGuard AI")
    canvas.restoreState()


def generate_vet_summary_pdf(
    *,
    summary: CatSummaryResponse,
    alerts: list[AlertOut],
    days: int = 30,
) -> bytes:
    """Render a clinic-ready 1-page A4 veterinary health telemetry PDF report."""
    buffer = io.BytesIO()
    page_width, _ = A4
    content_width = page_width - 64  # ~531.27pt

    doc = SimpleDocTemplate(
        buffer,
        pagesize=A4,
        leftMargin=32,
        rightMargin=32,
        topMargin=26,
        bottomMargin=42,
        title=f"Feline Health Summary - {summary.cat.name}",
        author="FelineGuard AI",
    )

    base_styles = getSampleStyleSheet()
    title_style = ParagraphStyle(
        "FGTitle",
        parent=base_styles["Normal"],
        fontName="Helvetica-Bold",
        fontSize=14,
        leading=17,
        textColor=INK,
    )
    subtitle_style = ParagraphStyle(
        "FGSubtitle",
        parent=base_styles["Normal"],
        fontName="Helvetica",
        fontSize=8.5,
        leading=11,
        textColor=MUTED,
    )
    meta_right_style = ParagraphStyle(
        "FGMetaRight",
        parent=base_styles["Normal"],
        fontName="Helvetica",
        fontSize=8,
        leading=11,
        alignment=2,
        textColor=MUTED,
    )
    section_heading_style = ParagraphStyle(
        "FGSectionHeading",
        parent=base_styles["Normal"],
        fontName="Helvetica-Bold",
        fontSize=9.5,
        leading=12,
        textColor=INK,
    )
    cell_style = ParagraphStyle(
        "FGCell",
        parent=base_styles["Normal"],
        fontName="Helvetica",
        fontSize=7.5,
        leading=9.5,
        textColor=INK,
    )
    cell_muted_style = ParagraphStyle(
        "FGCellMuted",
        parent=cell_style,
        textColor=MUTED,
    )
    cell_bold_style = ParagraphStyle(
        "FGCellBold",
        parent=cell_style,
        fontName="Helvetica-Bold",
    )

    cat = summary.cat
    device = summary.device
    generated_at = datetime.now(TAIPEI_TZ).strftime("%Y-%m-%d %H:%M UTC+8")

    story: list = []

    # 1. Header Block
    header_table = Table(
        [
            [
                [
                    Paragraph("Feline Health Telemetry &amp; Anomaly Summary", title_style),
                    Paragraph(
                        f"FelineGuard AI Clinical Telemetry Brief &bull; Lookback Window: Last {days} days",
                        subtitle_style,
                    ),
                ],
                Paragraph(
                    f"<b>Generated:</b> {escape(generated_at)}<br/>"
                    f"<b>Cat ID:</b> {escape(cat.id)}",
                    meta_right_style,
                ),
            ]
        ],
        colWidths=[content_width * 0.68, content_width * 0.32],
    )
    header_table.setStyle(
        TableStyle(
            [
                ("VALIGN", (0, 0), (-1, -1), "TOP"),
                ("LEFTPADDING", (0, 0), (-1, -1), 0),
                ("RIGHTPADDING", (0, 0), (-1, -1), 0),
                ("TOPPADDING", (0, 0), (-1, -1), 0),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
            ]
        )
    )
    story.append(header_table)

    age_str = f"{cat.age_years:.1f} yrs" if cat.age_years is not None else "—"
    weight_str = (
        f"{cat.baseline_weight_g:,.0f} g ({cat.baseline_weight_g / 1000:.2f} kg)"
        if cat.baseline_weight_g is not None
        else "—"
    )
    if device is not None:
        batt = f"{device.battery_pct}%" if device.battery_pct is not None else "—"
        device_str = f"{device.id} (Batt {batt})"
    else:
        device_str = "No sensor paired"

    profile_table = Table(
        [
            [
                Paragraph(f"<b>Patient:</b> {escape(cat.name)}", cell_style),
                Paragraph(f"<b>Age:</b> {escape(age_str)}", cell_style),
                Paragraph(f"<b>Breed:</b> {escape(cat.breed or '—')}", cell_style),
                Paragraph(f"<b>Baseline Wt:</b> {escape(weight_str)}", cell_style),
            ],
            [
                Paragraph(f"<b>Device:</b> {escape(device_str)}", cell_style),
                Paragraph(
                    f"<b>Medical Notes:</b> {escape(_truncate(cat.medical_notes, 130))}",
                    cell_style,
                ),
                "",
                "",
            ],
        ],
        colWidths=[
            content_width * 0.25,
            content_width * 0.17,
            content_width * 0.28,
            content_width * 0.30,
        ],
    )
    profile_table.setStyle(
        TableStyle(
            [
                ("SPAN", (1, 1), (3, 1)),
                ("BACKGROUND", (0, 0), (-1, -1), SURFACE),
                ("BOX", (0, 0), (-1, -1), 0.75, BORDER),
                ("INNERGRID", (0, 0), (-1, -1), 0.4, BORDER),
                ("LEFTPADDING", (0, 0), (-1, -1), 6),
                ("RIGHTPADDING", (0, 0), (-1, -1), 6),
                ("TOPPADDING", (0, 0), (-1, -1), 4),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
                ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
            ]
        )
    )
    story.append(profile_table)
    story.append(Spacer(1, 8))

    # 2. Executive Health Status Box & Baseline Comparison Table
    status_cfg = STATUS_STYLES.get(summary.current_status, STATUS_STYLES["NORMAL"])
    status_badge_style = ParagraphStyle(
        "FGStatusBadge",
        parent=base_styles["Normal"],
        fontName="Helvetica-Bold",
        fontSize=10,
        leading=12,
        textColor=status_cfg["accent"],
    )
    status_desc_style = ParagraphStyle(
        "FGStatusDesc",
        parent=base_styles["Normal"],
        fontName="Helvetica",
        fontSize=8.5,
        leading=11,
        textColor=INK,
    )
    status_box = Table(
        [
            [
                Paragraph(f"STATUS: {status_cfg['label']}", status_badge_style),
                Paragraph(
                    f"{escape(status_cfg['summary'])} "
                    f"(Active unacknowledged alerts: {len(summary.active_alerts)})",
                    status_desc_style,
                ),
            ]
        ],
        colWidths=[content_width * 0.22, content_width * 0.78],
    )
    status_box.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, -1), status_cfg["bg"]),
                ("BOX", (0, 0), (-1, -1), 0.9, status_cfg["border"]),
                ("LINEBEFORE", (0, 0), (0, -1), 3.0, status_cfg["accent"]),
                ("LEFTPADDING", (0, 0), (-1, -1), 8),
                ("RIGHTPADDING", (0, 0), (-1, -1), 8),
                ("TOPPADDING", (0, 0), (-1, -1), 6),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 6),
                ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
            ]
        )
    )
    story.append(status_box)
    story.append(Spacer(1, 6))

    recent_3d = _compute_recent_3d(summary)
    b7 = summary.baseline_7d
    comp_rows = [
        [
            Paragraph("<b>Metric</b>", cell_bold_style),
            Paragraph(
                f"<b>7-Day Rolling Baseline ({b7.days_sampled}d sampled)</b>",
                cell_bold_style,
            ),
            Paragraph("<b>Recent 3-Day Average</b>", cell_bold_style),
            Paragraph("<b>Change vs. Baseline</b>", cell_bold_style),
        ],
        [
            "Daily Litter Visits",
            _fmt_num(b7.mean_daily_visits, 1, " /day"),
            _fmt_num(recent_3d["visits"], 1, " /day"),
            _fmt_delta(recent_3d["visits"], b7.mean_daily_visits),
        ],
        [
            "Avg Visit Duration",
            _fmt_num(b7.avg_duration_sec, 1, " sec"),
            _fmt_num(recent_3d["duration"], 1, " sec"),
            _fmt_delta(recent_3d["duration"], b7.avg_duration_sec),
        ],
        [
            "Daily Output",
            _fmt_num(b7.mean_daily_output_g, 1, " g/day"),
            _fmt_num(recent_3d["output"], 1, " g/day"),
            _fmt_delta(recent_3d["output"], b7.mean_daily_output_g),
        ],
        [
            "Daily Water Intake",
            _fmt_num(b7.mean_daily_water_ml, 1, " mL/day"),
            _fmt_num(recent_3d["water"], 1, " mL/day"),
            _fmt_delta(recent_3d["water"], b7.mean_daily_water_ml),
        ],
    ]
    comp_table = Table(
        comp_rows,
        colWidths=[
            content_width * 0.28,
            content_width * 0.28,
            content_width * 0.24,
            content_width * 0.20,
        ],
    )
    comp_table.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, 0), SURFACE),
                ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, ZEBRA]),
                ("BOX", (0, 0), (-1, -1), 0.75, BORDER),
                ("INNERGRID", (0, 0), (-1, -1), 0.4, BORDER),
                ("FONTNAME", (0, 1), (-1, -1), "Helvetica"),
                ("FONTSIZE", (0, 1), (-1, -1), 8),
                ("TEXTCOLOR", (0, 1), (-1, -1), INK),
                ("ALIGN", (1, 1), (-1, -1), "RIGHT"),
                ("ALIGN", (0, 0), (0, -1), "LEFT"),
                ("LEFTPADDING", (0, 0), (-1, -1), 6),
                ("RIGHTPADDING", (0, 0), (-1, -1), 6),
                ("TOPPADDING", (0, 0), (-1, -1), 3.5),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 3.5),
                ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
            ]
        )
    )
    story.append(comp_table)
    story.append(Spacer(1, 8))

    # 3. Triggered Anomaly Alerts Table
    story.append(Paragraph("Triggered Anomaly Alerts", section_heading_style))
    story.append(Spacer(1, 3))

    alert_header = [
        Paragraph("<b>Timestamp (UTC+8)</b>", cell_bold_style),
        Paragraph("<b>Severity</b>", cell_bold_style),
        Paragraph("<b>Alert Type</b>", cell_bold_style),
        Paragraph("<b>Plain-Language Summary</b>", cell_bold_style),
        Paragraph("<b>Status</b>", cell_bold_style),
    ]
    alert_rows: list[list] = [alert_header]
    alert_style_cmds: list = [
        ("BACKGROUND", (0, 0), (-1, 0), SURFACE),
        ("BOX", (0, 0), (-1, -1), 0.75, BORDER),
        ("INNERGRID", (0, 0), (-1, -1), 0.4, BORDER),
        ("LEFTPADDING", (0, 0), (-1, -1), 5),
        ("RIGHTPADDING", (0, 0), (-1, -1), 5),
        ("TOPPADDING", (0, 0), (-1, -1), 3),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 3),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
    ]

    if not alerts:
        alert_rows.append(
            [
                Paragraph("No anomalies detected in window.", cell_muted_style),
                "",
                "",
                "",
                "",
            ]
        )
        alert_style_cmds.append(("SPAN", (0, 1), (4, 1)))
        alert_style_cmds.append(("ALIGN", (0, 1), (0, 1), "CENTER"))
    else:
        max_alerts = 5
        shown = alerts[:max_alerts]
        for idx, alert in enumerate(shown, start=1):
            sev_cfg = STATUS_STYLES.get(alert.severity, STATUS_STYLES["WARNING"])
            sev_para_style = ParagraphStyle(
                f"Sev_{idx}",
                parent=cell_bold_style,
                textColor=sev_cfg["accent"],
            )
            ack_text = (
                f"Ack ({_format_taipei_ts(alert.acknowledged_at)})"
                if alert.acknowledged_at
                else "Active"
            )
            alert_rows.append(
                [
                    Paragraph(escape(_format_taipei_ts(alert.triggered_at)), cell_style),
                    Paragraph(escape(alert.severity), sev_para_style),
                    Paragraph(escape(alert.alert_type.replace("_", " ")), cell_style),
                    Paragraph(escape(_truncate(alert.message, 155)), cell_style),
                    Paragraph(escape(ack_text), cell_style),
                ]
            )
            alert_style_cmds.append(("BACKGROUND", (1, idx), (1, idx), sev_cfg["bg"]))

        if len(alerts) > max_alerts:
            extra = len(alerts) - max_alerts
            row_idx = len(alert_rows)
            alert_rows.append(
                [
                    Paragraph(
                        f"+ {extra} earlier alert(s) recorded in the {days}-day window.",
                        cell_muted_style,
                    ),
                    "",
                    "",
                    "",
                    "",
                ]
            )
            alert_style_cmds.append(("SPAN", (0, row_idx), (4, row_idx)))

    alerts_table = Table(
        alert_rows,
        colWidths=[
            content_width * 0.16,
            content_width * 0.11,
            content_width * 0.21,
            content_width * 0.40,
            content_width * 0.12,
        ],
    )
    alerts_table.setStyle(TableStyle(alert_style_cmds))
    story.append(alerts_table)
    story.append(Spacer(1, 8))

    # 4. Recent 14-Day Daily Trend Table
    recent_14 = summary.daily_series[-14:]
    story.append(
        Paragraph(
            f"Recent {len(recent_14)}-Day Daily Telemetry Trend",
            section_heading_style,
        )
    )
    story.append(Spacer(1, 3))

    trend_rows: list[list] = [
        [
            Paragraph("<b>Date</b>", cell_bold_style),
            Paragraph("<b>Visits</b>", cell_bold_style),
            Paragraph("<b>Avg Duration (s)</b>", cell_bold_style),
            Paragraph("<b>Output (g)</b>", cell_bold_style),
            Paragraph("<b>Water (mL)</b>", cell_bold_style),
            Paragraph("<b>Avg Weight (g)</b>", cell_bold_style),
        ]
    ]
    for bucket in recent_14:
        trend_rows.append(
            [
                bucket.date,
                str(bucket.visit_count),
                _fmt_num(bucket.avg_duration_sec, 1),
                _fmt_num(bucket.total_output_g, 1),
                _fmt_num(bucket.total_water_ml, 1),
                _fmt_num(bucket.avg_cat_weight_g, 0),
            ]
        )

    trend_table = Table(
        trend_rows,
        colWidths=[
            content_width * 0.18,
            content_width * 0.12,
            content_width * 0.18,
            content_width * 0.17,
            content_width * 0.17,
            content_width * 0.18,
        ],
    )
    trend_table.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, 0), SURFACE),
                ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, ZEBRA]),
                ("BOX", (0, 0), (-1, -1), 0.75, BORDER),
                ("INNERGRID", (0, 0), (-1, -1), 0.4, BORDER),
                ("FONTNAME", (0, 1), (-1, -1), "Helvetica"),
                ("FONTSIZE", (0, 1), (-1, -1), 7.5),
                ("TEXTCOLOR", (0, 1), (-1, -1), INK),
                ("ALIGN", (0, 0), (0, -1), "LEFT"),
                ("ALIGN", (1, 0), (-1, -1), "RIGHT"),
                ("LEFTPADDING", (0, 0), (-1, -1), 5),
                ("RIGHTPADDING", (0, 0), (-1, -1), 5),
                ("TOPPADDING", (0, 0), (-1, -1), 2.3),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 2.3),
                ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
            ]
        )
    )
    story.append(trend_table)

    doc.build(story, onFirstPage=_draw_footer, onLaterPages=_draw_footer)
    return buffer.getvalue()
