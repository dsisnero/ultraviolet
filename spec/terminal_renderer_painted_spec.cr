require "./spec_helper"

describe "TerminalRenderer painted cells" do
  it "records the cells changed on screen" do
    output = IO::Memory.new
    renderer = Ultraviolet::TerminalRenderer.new(output, ["TERM=xterm-256color"])
    renderer.fullscreen = true
    renderer.resize(10, 3)

    scr = Ultraviolet::ScreenBuffer.new(10, 3)
    frame = ->(content : String) do
      scr.clear
      Ultraviolet::StyledString.new(content).draw(scr, scr.bounds)
      output.clear
      renderer.render(scr)
      renderer.flush
      output.to_s
    end
    painted = ->(frame_out : String, area : Ultraviolet::Rectangle, want : Bool) do
      got = renderer.painted(area)
      got.should eq(want), "Painted(#{area.inspect}) = #{got}, want #{want}, wrote #{frame_out.inspect}"
    end

    frame_out = frame.call("abcdefgh\nijklmnop\nqrstuvwx")
    painted.call(frame_out, Ultraviolet.rect(7, 2, 1, 1), true)

    # Both ends of row 0 change. The cursor moves past its middle rather than
    # writing it again.
    frame_out = frame.call("Xbcdefgx\nijklmnop\nqrstuvwx")
    frame_out.should_not contain("bcdef")
    painted.call(frame_out, Ultraviolet.rect(0, 0, 1, 1), true)
    painted.call(frame_out, Ultraviolet.rect(7, 0, 1, 1), true)
    painted.call(frame_out, Ultraviolet.rect(1, 0, 6, 1), false)
    painted.call(frame_out, Ultraviolet.rect(0, 1, 10, 2), false)

    frame_out = frame.call("Xbcdefgx\nijklmnop\nqrstuvwx")
    painted.call(frame_out, Ultraviolet.rect(0, 0, 10, 3), false)

    # Writing cells to move the cursor over them paints them.
    frame_out = frame.call("Xbcdefgy\nijKlmnop\nqrstuvwx")
    frame_out.should contain("\r\nijK")
    painted.call(frame_out, Ultraviolet.rect(0, 1, 2, 1), true)

    # Deleting a cell moves the rest of the row, the blanks at its end too.
    frame_out = frame.call("bcdefgy\nijKlmnop\nqrstuvwx")
    frame_out.should contain(Ansi.delete_character(1))
    painted.call(frame_out, Ultraviolet.rect(9, 0, 1, 1), true)

    # An erase paints every cell, blank or not.
    renderer.erase
    frame_out = frame.call("bcdefgy\nijKlmnop\nqrstuvwx")
    painted.call(frame_out, Ultraviolet.rect(9, 0, 1, 3), true)
  end

  it "reports every row moved by a hard scroll" do
    output = IO::Memory.new
    renderer = Ultraviolet::TerminalRenderer.new(output, ["TERM=xterm-256color"])
    renderer.fullscreen = true
    renderer.scroll_optim = true
    renderer.resize(20, 4)

    scr = Ultraviolet::ScreenBuffer.new(20, 4)
    render = ->(content : String) do
      scr.clear
      Ultraviolet::StyledString.new(content).draw(scr, scr.bounds)
      renderer.render(scr)
      renderer.flush
    end

    render.call("aaa\nbbb\nccc\nxxx")
    output.clear
    render.call("bbb\nccc\nxxx\nddd")
    renderer.painted(Ultraviolet.rect(0, 0, 20, 4)).should be_true
  end
end
