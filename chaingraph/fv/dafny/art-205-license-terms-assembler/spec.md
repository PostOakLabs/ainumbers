# Proven properties

1. The model guarantees `o.template_id == template_id_of(template_id_raw)`.
2. The model guarantees `o.rendered_text == out_rendered_text(template_id_raw, fields)`. Pins rendered_text.
3. The model guarantees `o.rendered_html == out_rendered_html(template_id_raw, fields)`. Pins rendered_html.
4. The model guarantees `o.fields_used == out_fields_used(template_id_raw, fields)`. Pins fields_used.
5. The model guarantees `o.fields_missing == out_fields_missing(template_id_raw, fields)`.
6. The model guarantees `o.checks == out_checks(template_id_raw, fields)`. Pins checks (check id + pass).
7. The model guarantees `o.available_templates == out_available_templates()`. Pins available_templates.
