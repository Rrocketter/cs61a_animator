//// Animator -- an application for program-generated drawings.

import builtins
import data
import drawing
import editor
import errors
import gleam/float
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import gleam/string
import lustre
import lustre/attribute as attr
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import lustre/event
import parser
import render
import shape.{type Path}

/// Your app's public address, once you've deployed it in Problem 13, such as
/// "https://your-username.github.io/animator/".
pub const public_url = "https://rrocketter.github.io/cs61a_animator/"

/// Set to True if you would like your app's URL included in the course gallery.
pub const include_app_in_gallery = False

/// A link to your video from Problem 14, which anyone with the link can watch.
pub const video_url =
  "https://drive.google.com/file/d/13KH6rP075yHPDobaEZ8hXH6A0cDS9atU/view"

/// Set to True if you would like your video included in the course gallery.
pub const include_video_in_gallery = False

const default_code = "fn draw(shape_slider: Int) -> List(Path) {\n  [Path(Line(Point(0, 0), Point(100, 100)), 0, 10, 2)]\n}\n"

pub type Palette {
  Palette(name: String, colors: List(String))
}

// ── Model ──────────────────────────────────────────────────────────────────────

pub type Model {
  Model(
    // The code in the editor.
    source: String,
    drawings: List(data.Drawing),
    selected_drawing: String,
    shape_slider: Int,
    speed: Float,
    palette: Palette,
    cadence: Int,
    notice: String,
    // Whether the code editor is shown.
    code_open: Bool,
    output: String,
  )
}

pub type Msg {
  SetCode(String)
  SetShapeSlider(String)
  SetSpeed(String)
  SetPalette(String)
  SetCadence(String)
  SelectDrawing(String)

  // Layout controls
  ToggleCode
}

// ── Init ───────────────────────────────────────────────────────────────────────

pub fn init(_flags: Nil) -> #(Model, Effect(Msg)) {
  let #(library, notice) = case data.load_library() {
    Ok(library) -> #(library, "")
    Error(message) -> #(data.default_library(), "Couldn't load saved drawings: " <> message)
  }
  let source = case data.find_drawing(library.drawings, library.selected) {
    Some(drawing) -> drawing.source
    None -> default_code
  }
  let shape_slider = 10
  let speed = 1.0
  let palette = default_palette()
  let cadence = 1
  let initial_result = run_source(shape_slider, source)
  #(
    Model(
      source: source,
      drawings: library.drawings,
      selected_drawing: library.selected,
      shape_slider:,
      speed:,
      palette:,
      cadence:,
      notice:,
      code_open: True,
      output: result_output(initial_result),
    ),
    effect.batch([
      editor.mount(source, SetCode),
      effect.from(fn(_) { render.set_speed(speed) }),
      render_result(initial_result, palette, cadence),
    ]),
  )
}

// Parse and evaluate a draw function at the given shape-slider value, returning
// the rendered paths on success, or a human-readable message on failure.
fn run_source(shape_slider: Int, source: String) -> Result(List(Path), String) {
  case parser.parse_program(source, builtins.global_frame()) {
    Error(msg) -> Error(msg)
    Ok(program) ->
      drawing.try_draw(shape_slider, program)
      // Convert Error(EvalError) to Error(String) with a useful error message.
      |> result.map_error(errors.error_message)
  }
}

fn result_output(result: Result(List(Path), String)) -> String {
  case result {
    Ok(paths) -> string.inspect(paths)
    Error(message) -> message
  }
}

fn parse_speed(value: String) -> Result(Float, Nil) {
  case float.parse(value) {
    Ok(speed) -> Ok(speed)
    Error(Nil) -> int.parse(value) |> result.map(int.to_float)
  }
}

fn render_result(
  result: Result(List(Path), String),
  palette: Palette,
  cadence: Int,
) -> Effect(Msg) {
  effect.from(fn(_) {
    render.reset_clock()
    case result {
      Ok(paths) -> render.set_drawing(color_paths(paths, palette.colors, cadence))
      Error(_) -> render.set_drawing([])
    }
  })
}

fn default_palette() -> Palette {
  Palette(
    name: "Ember",
    colors: ["#ff6b35", "#f7c548", "#d62828", "#f77f00", "#fcbf49"],
  )
}

fn palettes() -> List(Palette) {
  [
    default_palette(),
    Palette(
      name: "Tidepool",
      colors: ["#4cc9f0", "#4361ee", "#3a0ca3", "#72efdd", "#4895ef"],
    ),
    Palette(
      name: "Forest",
      colors: ["#80b918", "#55a630", "#2b9348", "#aacc00", "#007f5f"],
    ),
    Palette(
      name: "Prism",
      colors: ["#f72585", "#b5179e", "#7209b7", "#560bad", "#4cc9f0"],
    ),
  ]
}

fn find_palette(name: String) -> Option(Palette) {
  find_palette_in(palettes(), name)
}

fn find_palette_in(palettes: List(Palette), name: String) -> Option(Palette) {
  case palettes {
    [] -> None
    [palette, ..rest] ->
      case palette.name == name {
        True -> Some(palette)
        False -> find_palette_in(rest, name)
      }
  }
}

fn color_paths(
  paths: List(Path),
  palette: List(String),
  cadence: Int,
) -> List(render.RenderPath) {
  color_paths_from(paths, palette, palette, cadence, [])
}

fn color_paths_from(
  paths: List(Path),
  full_palette: List(String),
  remaining_colors: List(String),
  cadence: Int,
  acc: List(render.RenderPath),
) -> List(render.RenderPath) {
  case paths {
    [] -> list.reverse(acc)
    [_, ..] ->
      case remaining_colors {
        [] ->
          color_paths_from(paths, full_palette, full_palette, cadence, acc)
        [color, ..rest_colors] -> {
          let #(remaining_paths, colored_acc) =
            color_group(paths, color, cadence, acc)
          color_paths_from(
            remaining_paths,
            full_palette,
            rest_colors,
            cadence,
            colored_acc,
          )
        }
      }
  }
}

fn color_group(
  paths: List(Path),
  color: String,
  count: Int,
  acc: List(render.RenderPath),
) -> #(List(Path), List(render.RenderPath)) {
  case count <= 0 {
    True -> #(paths, acc)
    False ->
      case paths {
        [] -> #([], acc)
        [path, ..rest] ->
          color_group(
            rest,
            color,
            count - 1,
            [render.render_path(path, color), ..acc],
          )
      }
  }
}

fn update_source(
  drawings: List(data.Drawing),
  selected: String,
  source: String,
) -> List(data.Drawing) {
  list.map(drawings, fn(drawing) {
    case drawing.name == selected {
      True -> data.Drawing(..drawing, source:)
      False -> drawing
    }
  })
}

fn open_drawing(
  model: Model,
  name: String,
  drawings: List(data.Drawing),
  source: String,
) -> #(Model, Effect(Msg)) {
  #(
    Model(
      ..model,
      source:,
      drawings:,
      selected_drawing: name,
      notice: "",
    ),
    effect.batch([
      editor.mount(source, SetCode),
      effect.from(fn(dispatch) { dispatch(SetCode(source)) }),
    ]),
  )
}

// ── Update ─────────────────────────────────────────────────────────────────────

pub fn update(model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    ToggleCode -> #(Model(..model, code_open: !model.code_open), effect.none())

    // After each keystroke in the editor, evaluate user code and report errors.
    SetCode(text) -> {
      let result = run_source(model.shape_slider, text)
      let drawings = update_source(model.drawings, model.selected_drawing, text)
      let library = data.Library(drawings:, selected: model.selected_drawing)
      #(
        Model(..model, output: result_output(result), source: text, drawings:, notice: ""),
        effect.batch([
          render_result(result, model.palette, model.cadence),
          effect.from(fn(_) { data.save_library(library) }),
        ]),
      )
    }

    SetShapeSlider(value) ->
      case int.parse(value) {
        Ok(shape_slider) -> {
          let result = run_source(shape_slider, model.source)
          #(
            Model(..model, shape_slider:, output: result_output(result)),
            render_result(result, model.palette, model.cadence),
          )
        }
        Error(Nil) ->
          #(
            Model(..model, output: "Invalid shape slider value."),
            effect.none(),
          )
      }

    SetSpeed(value) ->
      case parse_speed(value) {
        Ok(speed) ->
          #(
            Model(..model, speed:, output: model.output),
            effect.from(fn(_) { render.set_speed(speed) }),
          )
        Error(Nil) ->
          #(
            Model(..model, output: "Invalid speed value."),
            effect.none(),
          )
      }

    SetPalette(name) ->
      case find_palette(name) {
        Some(palette) -> {
          let result = run_source(model.shape_slider, model.source)
          #(
            Model(..model, palette:, output: result_output(result), notice: ""),
            render_result(result, palette, model.cadence),
          )
        }
        None ->
          #(
            Model(..model, notice: "That color palette could not be found."),
            effect.none(),
          )
      }

    SetCadence(value) ->
      case int.parse(value) {
        Ok(cadence) ->
          case cadence == 1 || cadence == 2 || cadence == 4 {
            True -> {
              let result = run_source(model.shape_slider, model.source)
              #(
                Model(..model, cadence:, output: result_output(result), notice: ""),
                render_result(result, model.palette, cadence),
              )
            }
            False ->
              #(
                Model(..model, notice: "Choose a cadence of one, two, or four paths."),
                effect.none(),
              )
          }
        Error(Nil) ->
          #(
            Model(..model, notice: "Choose a cadence of one, two, or four paths."),
            effect.none(),
          )
      }

    SelectDrawing("") -> {
      let name = data.prompt_drawing_name()
      case name {
        "" -> #(model, effect.none())
        _ ->
          case data.find_drawing(model.drawings, name) {
            Some(_) ->
              #(
                Model(..model, notice: "A drawing with that name already exists."),
                effect.none(),
              )
            None -> {
              let drawing = data.Drawing(name, default_code)
              let drawings = list.append(model.drawings, [drawing])
              open_drawing(model, name, drawings, default_code)
            }
          }
      }
    }

    SelectDrawing(name) ->
      case data.find_drawing(model.drawings, name) {
        Some(drawing) -> open_drawing(model, name, model.drawings, drawing.source)
        None ->
          #(
            Model(..model, notice: "That drawing could not be found."),
            effect.none(),
          )
      }
  }
}

// ── View ──────────────────────────────────────────────────────────────────
//
// Two side-by-side panes: the code editor on the left and its rendered output on
// the right. The code column can be hidden to expand the right pane.

pub fn view(model: Model) -> Element(Msg) {
  let app_class = case model.code_open {
    True -> "app"
    False -> "app code-hidden"
  }
  // The code column still exists even when hidden (CSS collapses it) so the
  // mounted CodeMirror editor keeps its state across show/hide.
  html.div([attr.class(app_class)], [
    html.div([attr.class("code-col")], [
      view_controls(model),
      editor.view_panel(ToggleCode),
    ]),
    view_anim(model),
  ])
}

fn view_controls(model: Model) -> Element(Msg) {
  let drawing_options =
    list.map(model.drawings, fn(drawing) {
      html.option(
        [
          attr.value(drawing.name),
          attr.selected(drawing.name == model.selected_drawing),
        ],
        drawing.name,
      )
    })
  let palette_options =
    list.map(palettes(), fn(palette) {
      html.option(
        [
          attr.value(palette.name),
          attr.selected(palette.name == model.palette.name),
        ],
        palette.name,
      )
    })
  let cadence_value = int.to_string(model.cadence)
  let cadence_options =
    list.map(
      [
        #("1", "Each path"),
        #("2", "Pairs"),
        #("4", "Groups of four"),
      ],
      fn(option) {
        let #(value, label) = option
        html.option(
          [attr.value(value), attr.selected(value == cadence_value)],
          label,
        )
      },
    )
  html.div([attr.class("control-panel")], [
    html.div([attr.class("control-row")], [
      html.label([attr.attribute("for", "drawing-select")], [html.text("Drawing")]),
      html.select(
        [
          attr.id("drawing-select"),
          attr.attribute("data-test-id", "drawing-select"),
          attr.value(model.selected_drawing),
          event.on_change(SelectDrawing),
        ],
        list.append(drawing_options, [
          html.option([attr.value("")], "New drawing..."),
        ]),
      ),
    ]),
    html.div([attr.class("control-row")], [
      html.label([attr.attribute("for", "shape-slider")], [html.text("Shape")]),
      html.input([
        attr.id("shape-slider"),
        attr.type_("range"),
        attr.min("0"),
        attr.max("100"),
        attr.step("1"),
        attr.value(int.to_string(model.shape_slider)),
        attr.attribute("data-test-id", "shape-slider"),
        event.on_input(SetShapeSlider),
      ]),
      html.span([], [html.text(int.to_string(model.shape_slider))]),
    ]),
    html.div([attr.class("control-row")], [
      html.label([attr.attribute("for", "speed-slider")], [html.text("Speed")]),
      html.input([
        attr.id("speed-slider"),
        attr.type_("range"),
        attr.min("-2"),
        attr.max("2"),
        attr.step("0.1"),
        attr.value(float.to_string(model.speed)),
        attr.attribute("data-test-id", "speed-slider"),
        event.on_input(SetSpeed),
      ]),
      html.span([], [html.text(float.to_string(model.speed) <> "x")]),
    ]),
    html.div([attr.class("control-row")], [
      html.label([attr.attribute("for", "palette-select")], [html.text("Palette")]),
      html.select(
        [
          attr.id("palette-select"),
          attr.value(model.palette.name),
          event.on_change(SetPalette),
        ],
        palette_options,
      ),
    ]),
    html.div([attr.class("control-row")], [
      html.label([attr.attribute("for", "cadence-select")], [html.text("Color cadence")]),
      html.select(
        [
          attr.id("cadence-select"),
          attr.value(cadence_value),
          event.on_change(SetCadence),
        ],
        cadence_options,
      ),
    ]),
    case model.notice {
      "" -> element.none()
      notice -> html.p([attr.class("control-notice")], [html.text(notice)])
    },
  ])
}

fn view_anim(model: Model) -> Element(Msg) {
  html.div([attr.class("canvas-area")], [
    html.canvas([attr.id("animation-canvas"), attr.class("canvas")]),
    view_reveal_code(model),
    html.pre([attr.class("output")], [html.text(model.output)]),
  ])
}

// The button that brings the code column back, overlaid on the top-left of the
// right pane. Nothing is rendered while the column is already showing (its own
// header holds the button that hides it).
fn view_reveal_code(model: Model) -> Element(Msg) {
  case model.code_open {
    True -> element.none()
    False ->
      html.button(
        [
          attr.class("icon-btn reveal-code"),
          attr.attribute("title", "Show code"),
          event.on_click(ToggleCode),
        ],
        [html.text("⟩")],
      )
  }
}

// ── Main ───────────────────────────────────────────────────────────────────────

pub fn main() -> Nil {
  let app = lustre.application(init, update, view)
  let assert Ok(_) = lustre.start(app, "#app", Nil)
  Nil
}
