defmodule Shop.Reports do
  @moduledoc "Used by worker_a only. Its nimble_totp use must not reach builds without worker_a."
  def signed(text),
    do:
      "#{text} [#{NimbleTOTP.verification_code("JBSWY3DPEHPK3PXP" |> Base.decode32!(), time: 0)}]"
end
