//! `tally` — the binary entry point.
//!
//! A thin wrapper: it parses the command line, installs the `tracing`
//! subscriber and miette's fancy diagnostics, and hands everything to
//! [`tally::commands::dispatch`]. All behaviour lives in the library.

use clap::Parser;
use miette::{IntoDiagnostic, Result};
use tally::cli::Cli;

#[tokio::main]
async fn main() -> Result<()> {
    let cli = Cli::parse();

    miette::set_hook(Box::new(|_| {
        Box::new(miette::MietteHandlerOpts::new().unicode(true).build())
    }))
    .into_diagnostic()?;

    tally::init_logging(&cli.common);

    tally::commands::dispatch(cli).await
}
