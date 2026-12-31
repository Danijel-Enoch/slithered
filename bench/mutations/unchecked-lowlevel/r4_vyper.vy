# pragma version 0.4.3

@external
def ping(t: address):
    raw_call(t, b"", revert_on_failure=False)
