# pragma version 0.3.7

@external
def kill():
    selfdestruct(msg.sender)
