//! Structured log line toolkit.
//!
//! One record per line, shaped `<ts_ms> <LEVEL> <component> [key=value ...]`.
//! The crate is split into single-purpose modules:
//!
//! * [`grammar`] — winnow parser (syntax) and the incremental [`grammar::LineParser`].
//! * [`model`] — the validated [`Record`] and its newtypes.
//! * [`engine`] — mergeable scatter → fold → reduce aggregation primitives.
//! * [`build`] — a typestate [`build::Pipeline`] over that engine.
//! * [`numeric`] — dense `components × levels` count matrices.
//! * [`graph`] — dependency analysis over the reserved `parent` attribute.
//! * [`source`] — runtime-agnostic async record sources.
//! * [`error`] — the shared error type.
//!
//! ```
//! use tally_core::build::{Key, count_by};
//! use tally_core::parse_line;
//!
//! let records: Vec<_> = ["1 INFO engine", "2 ERROR engine", "3 INFO db"]
//!     .iter()
//!     .map(|line| parse_line(line).expect("valid line"))
//!     .collect();
//! let counts = count_by().records(&records).key(Key::Component).call();
//! assert_eq!(counts.get("engine"), Some(&2));
//! ```

pub mod build;
pub mod engine;
pub mod error;
pub mod grammar;
pub mod graph;
pub mod model;
pub mod numeric;
pub mod source;

pub use error::{LibError, ParseError, ValidationError};
pub use grammar::parse_line;
pub use model::{Component, Level, Percent, Record, PARENT_ATTR};
