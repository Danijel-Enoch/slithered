# pragma version 0.4.3

@external
@view
def roll() -> uint256:
    return convert(keccak256(concat(b"", convert(block.timestamp, bytes32))), uint256) % 6
