exclude = if System.otp_release() < "26", do: [:exhaustive, :shared_binaries], else: [:exhaustive]
ExUnit.start(exclude: exclude)
MDExPure.Test.Reference.start()
