module HalfSaturationDef

using EcologicalNetworksDynamics: Nutrients
using EcologicalNetworksDynamics.Interface: EN, SL, IT, @alias

const s, S = SL.EdgeField(:nutrients_producers, :half_saturation)
SL.name_variants(::S) = (
    :half_saturation,
    :half_saturations,
    :HalfSaturation,
    :HalfSaturations,
    :h,
)
SL.type(::S) = Float64
IT.early_check(::S, c::Real) = IT.non_negative(Float64, c)

const HalfSaturation, _HalfSaturation = IT.define_web_field_component(Nutrients, s;
    requires = [EN.Foodweb, Nutrients.Nodes])
@alias nutrients.half_saturation nutrients_producers.half_saturation

end
local HalfSaturation, _HalfSaturation # (reassure JuliaLS)
