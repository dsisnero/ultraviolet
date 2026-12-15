require "./spec_helper"

module TerminalRendererContentSpecHelper
  def self.points_into?(s : String, frame : String) : Bool
    return false if s.empty? || frame.empty?

    p = s.to_unsafe.address
    lo = frame.to_unsafe.address
    p >= lo && p < lo + frame.bytesize
  end
end

describe "TerminalRenderer frame content ownership" do
  it "copies cell content out of styled frames in the screen model" do
    frames = [
      "hello     \nabcdefghij\n世界ab    \nabcdefghij\nabcdefghij\nhé        ",
      "hello!    \nabcdeXghij\n世界abc   \n        ij\na         \nhéé       ",
      "hello!?   \nabcdeYghij\n世界abcd  \n          \nab        \nhééé      ",
    ]

    renderer = Ultraviolet::TerminalRenderer.new(IO::Memory.new, ["TERM=xterm-256color"])
    renderer.fullscreen = true
    renderer.resize(10, 6)
    buf = Ultraviolet::ScreenBuffer.new(10, 6)
    frames.each_with_index do |frame, i|
      Ultraviolet::StyledString.new(frame).draw(buf, buf.bounds)
      renderer.render(buf)
      renderer.flush
      renderer.curbuf.not_nil!.string.should eq(buf.string), "after frame #{i}"

      kept = 0
      first = ""
      renderer.curbuf.not_nil!.height.times do |y|
        renderer.curbuf.not_nil!.line_at(y).cells.each_with_index do |c, x|
          frames[0..i].each_with_index do |f, j|
            if TerminalRendererContentSpecHelper.points_into?(c.content, f)
              first = "cell #{x},#{y} (#{c.content.inspect}) into frame #{j}" if kept == 0
              kept += 1
            end
          end
        end
      end
      kept.should eq(0), first
    end
  end
end
