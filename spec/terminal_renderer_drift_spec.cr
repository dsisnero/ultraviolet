require "./spec_helper"

module TerminalRendererDriftSpecHelper
  def self.render_rows(
    renderer : Ultraviolet::TerminalRenderer,
    output : IO::Memory,
    buf : Ultraviolet::ScreenBuffer,
    rows : Array(String),
  ) : Int32
    before = output.to_slice.size
    buf.clear
    Ultraviolet::StyledString.new(rows.join("\n")).draw(buf, buf.bounds)
    renderer.render(buf)
    renderer.flush
    output.to_slice.size - before
  end

  def self.wide_rows(glyph : String, n : Int32) : Array(String)
    rows = [] of String
    30.times do |i|
      rows << "row %02d static text %s" % [i, glyph]
    end
    rows << "counter #{n}"
    rows
  end
end

describe "TerminalRenderer drift row skipping" do
  it "does not repaint unchanged wide rows" do
    bytes_per_frame = ->(glyph : String) do
      output = IO::Memory.new
      renderer = Ultraviolet::TerminalRenderer.new(output, ["TERM=xterm-256color"])
      renderer.fullscreen = true
      renderer.resize(80, 31)
      buf = Ultraviolet::ScreenBuffer.new(80, 31)

      TerminalRendererDriftSpecHelper.render_rows(renderer, output, buf, TerminalRendererDriftSpecHelper.wide_rows(glyph, 0))
      frames = 10
      total = 0
      (1..frames).each do |n|
        total += TerminalRendererDriftSpecHelper.render_rows(
          renderer, output, buf, TerminalRendererDriftSpecHelper.wide_rows(glyph, n)
        )
      end
      total // frames
    end

    ascii = bytes_per_frame.call("")
    ["日本語", "👍"].each do |glyph|
      got = bytes_per_frame.call(glyph)
      got.should be <= ascii + 100
    end
  end

  it "repaints a changed wide row" do
    output = IO::Memory.new
    renderer = Ultraviolet::TerminalRenderer.new(output, ["TERM=xterm-256color"])
    renderer.fullscreen = true
    renderer.resize(80, 31)
    buf = Ultraviolet::ScreenBuffer.new(80, 31)

    rows = TerminalRendererDriftSpecHelper.wide_rows("日本語", 0)
    TerminalRendererDriftSpecHelper.render_rows(renderer, output, buf, rows)

    rows[5] = "row 05 changed text 日本"
    before = output.to_slice.size
    TerminalRendererDriftSpecHelper.render_rows(renderer, output, buf, rows)
    written = String.new(output.to_slice[before..])
    written.should contain("changed text 日本")
  end
end
