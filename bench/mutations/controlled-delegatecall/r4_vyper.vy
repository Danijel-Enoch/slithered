# pragma version 0.4.3

@external
def run(target: address, d: Bytes[1_024]):
    raw_call(target, d, is_delegate_call=True)
