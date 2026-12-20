extends RefCounted

## v1. 손·등 기준은 관절 전역 자세의 오른쪽에 곱한다. 몸체 배율은 부모 한 곳에만 적용한다.
const POLE_HAND := Transform3D(Basis(Vector3(0, -0.931055844, 0.364876837), Vector3(1, 0, 0), Vector3(0, 0.364876837, 0.931055844)), Vector3(0, -0.0469290018, 0.0132915378))
const POLE_STOW := Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 0.771814823, 0.63584739), Vector3(0, 0.63584739, -0.771814823)), Vector3(-0.102225803, -0.194182813, 0.0500000007))
const POLE_TIP := Vector3(0, 0.858, 0)
const SHIELD_HAND := Transform3D(Basis(Vector3(0, -0.747798145, 0.663926244), Vector3(0, 0.663926244, 0.747798145), Vector3(-1, 0, 0)), Vector3(0, -0.0474061966, -0.0126953125))
const SHIELD_STOW := Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)), Vector3(-0.106225803, -0.08718279, 0))
const SHIELD_FRONT := Vector3(0.1065, 0, 0)
const BOW_HAND := Transform3D(Basis(Vector3(0, -0.594822764, -0.803856909), Vector3(1, 0, 0), Vector3(0, -0.803856909, 0.594822764)), Vector3(0, -0.0472222269, -0.0145394802))
const BOW_STOW := Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0.672822058, -0.739804387), Vector3(0, 0.739804387, 0.672822058)), Vector3(-0.245181337, -0.0889384747, 0))
const BOW_LAUNCH := Vector3(0, 0.05, 0)
const BOW_NOCK := Vector3(-0.092, 0.05, 0)
const BOW_FULL_DRAW := Vector3(-0.239, 0.05, 0)
const QUIVER_STOW := Transform3D(Basis(Vector3(-0.998593807, -0.0404639952, -0.0342510156), Vector3(-0.0530138351, 0.762198985, 0.645168364), Vector3(0, 0.646076918, -0.763272345)), Vector3(-0.153181344, -0.209938496, -0.0839999989))
const ARROW_STOW := Transform3D(Basis(Vector3(0.0530138388, -0.762199044, -0.645168424), Vector3(0, 0.646076918, -0.763272285), Vector3(0.998593867, 0.0404639952, 0.0342510194)), Vector3(-0.176181331, 0.123061478, 0.199000001))
const ARROW_TIP := Vector3(0.425, 0, 0)
const ARROW_NOCK := Vector3(0, 0, 0)
const DRAW_HAND := Vector3(0.0114999774, -0.069128602, 0.040905205)
