//// The library of saved drawings. A drawing is a name and the source of its draw
//// function.

import examples
import gleam/dynamic/decode
import gleam/json
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/string

const storage_key = "animator-drawing-library"

pub type Drawing {
  Drawing(name: String, source: String)
}

pub type Library {
  Library(drawings: List(Drawing), selected: String)
}

pub fn default_library() -> Library {
  let drawings =
    list.map(examples.all, fn(example) {
      let #(name, source) = example
      Drawing(name:, source:)
    })
  case drawings {
    [first, ..] -> Library(drawings:, selected: first.name)
    [] -> Library(drawings: [], selected: "")
  }
}

pub fn find_drawing(drawings: List(Drawing), name: String) -> Option(Drawing) {
  case drawings {
    [] -> None
    [drawing, ..rest] ->
      case drawing.name == name {
        True -> Some(drawing)
        False -> find_drawing(rest, name)
      }
  }
}

pub fn load_library() -> Result(Library, String) {
  case storage_get(storage_key) {
    Error(Nil) -> Ok(default_library())
    Ok(encoded) ->
      case json.parse(encoded, using: library_decoder()) {
        Error(error) -> Error(string.inspect(error))
        Ok(library) ->
          case find_drawing(library.drawings, library.selected) {
            Some(_) -> Ok(library)
            None -> Error("The saved drawing library has no selected drawing.")
          }
      }
  }
}

pub fn save_library(library: Library) -> Nil {
  let encoded =
    json.object([
      #("selected", json.string(library.selected)),
      #(
        "drawings",
        json.array(library.drawings, fn(drawing) {
          json.object([
            #("name", json.string(drawing.name)),
            #("source", json.string(drawing.source)),
          ])
        }),
      ),
    ])
    |> json.to_string
  storage_set(storage_key, encoded)
}

fn library_decoder() -> decode.Decoder(Library) {
  use drawings <- decode.field(
    "drawings",
    decode.list(of: drawing_decoder()),
  )
  use selected <- decode.field("selected", decode.string)
  decode.success(Library(drawings:, selected:))
}

fn drawing_decoder() -> decode.Decoder(Drawing) {
  use name <- decode.field("name", decode.string)
  use source <- decode.field("source", decode.string)
  decode.success(Drawing(name:, source:))
}

// ── localStorage (data_ffi.mjs) ───────────────────────────────────────────────

/// The string stored in localStorage under key, or an Error if there isn't one.
@external(javascript, "./data_ffi.mjs", "storageGet")
pub fn storage_get(key: String) -> Result(String, Nil)

/// Store value in localStorage under key, replacing anything already there. If that
/// isn't possible, this logs the reason to the browser console.
@external(javascript, "./data_ffi.mjs", "storageSet")
pub fn storage_set(key: String, value: String) -> Nil

// ── The new-drawing prompt (data_ffi.mjs) ─────────────────────────────────────

/// Prompt the user to name a new drawing; "" (empty string) means they
/// cancelled or left it blank.
@external(javascript, "./data_ffi.mjs", "promptDrawingName")
pub fn prompt_drawing_name() -> String
