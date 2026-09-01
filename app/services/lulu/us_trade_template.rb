module Lulu
  module UsTradeTemplate
    POINTS_PER_INCH = 72
    TRIM_WIDTH = 432
    TRIM_HEIGHT = 648
    INTERIOR_BLEED = 9
    SAFETY_MARGIN = 36

    PAPERBACK_BLEED = 9
    CASEWRAP_WRAP = 45
    HARDCOVER_PANEL_WIDTH = 450
    HARDCOVER_PANEL_HEIGHT = 684

    DUST_JACKET_OUTER_BLEED = 18
    DUST_JACKET_FLAP_SECTION_WIDTH = 243
    DUST_JACKET_PANEL_WIDTH = 450
    DUST_JACKET_PANEL_HEIGHT = 666

    HARDCOVER_SPINE_WIDTHS = {
      84 => 0.25, 140 => 0.5, 168 => 0.625, 194 => 0.6875, 222 => 0.75,
      250 => 0.8125, 278 => 0.875, 306 => 0.9375, 334 => 1.0, 360 => 1.0625,
      388 => 1.125, 416 => 1.1875, 444 => 1.25, 472 => 1.3125, 500 => 1.375,
      528 => 1.4375, 556 => 1.5, 582 => 1.5625, 610 => 1.625, 638 => 1.6875,
      666 => 1.75, 694 => 1.8125, 722 => 1.875, 750 => 1.9375, 778 => 2.0,
      800 => 2.0625
    }.freeze

    module_function

    def hardcover_spine_width(page_count)
      HARDCOVER_SPINE_WIDTHS.find { |maximum, _| page_count <= maximum }&.last || 2.125
    end

    def spine_width_points(page_count, binding_type)
      inches = if binding_type == "paperback"
        (page_count / 444.0) + 0.06
      else
        hardcover_spine_width(page_count)
      end
      inches * POINTS_PER_INCH
    end

    def cover_dimensions(page_count, binding_type)
      case binding_type
      when "paperback"
        spine_width = spine_width_points(page_count, binding_type)
        { "width" => (TRIM_WIDTH * 2 + PAPERBACK_BLEED * 2 + spine_width).round(3), "height" => (TRIM_HEIGHT + PAPERBACK_BLEED * 2).to_f, "unit" => "pt" }
      when "casewrap"
        spine_width = spine_width_points(page_count, binding_type)
        { "width" => (CASEWRAP_WRAP * 2 + HARDCOVER_PANEL_WIDTH * 2 + spine_width).round(3), "height" => (HARDCOVER_PANEL_HEIGHT + CASEWRAP_WRAP * 2).to_f, "unit" => "pt" }
      else
        spine_width = spine_width_points(page_count, binding_type)
        width = DUST_JACKET_OUTER_BLEED * 2 + DUST_JACKET_FLAP_SECTION_WIDTH * 2 + DUST_JACKET_PANEL_WIDTH * 2 + spine_width
        { "width" => width.round(3), "height" => (DUST_JACKET_PANEL_HEIGHT + DUST_JACKET_OUTER_BLEED * 2).to_f, "unit" => "pt" }
      end
    end
  end
end
