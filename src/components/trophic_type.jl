module TrophicTypeDef

using EcologicalNetworksDynamics.Interface:
    EN, ST, SL, CS, IT, Model, Blueprint, @alias, @bp_construct

# Specialize selector for this data type.
const s, S = SL.NodeField(:species, :trophic_type)
SL.name_variants(::S) = (:trophic_type, :trophic_types, :TrophicType, :TrophicTypes, :tt)
SL.type(::S) = Symbol
IT.early_check(::S, tt) = IT.name_among([:producer, :consumer], tt)

# Define component.
const TrophicType, _TrophicType = IT.define_node_field_component(EN, s)

# ==========================================================================================
# This defines two actual subclasses of species with their own sets of fields.

depends = (TrophicType,)
const p, _P = SL.Class(:producers)
const c, _C = SL.Class(:consumers)
# TODO: fix that there is no need for a short prefix for them: subclasses.
SL.name_variants(::_P) = (:_, :producer, :producers, :Producer, :Producers)
SL.name_variants(::_C) = (:_, :consumer, :consumers, :Consumer, :Consumers)
SL.component(::Union{_P,_C}) = TrophicType
IT.define_class_properties(EN, p; depends)
IT.define_class_properties(EN, c; depends)

# And a web linking producers together.
const w, _W = SL.Web(:inter_producer)
SL.name_variants(::_W) = (:inter_producer, :InterProducers)
SL.sidenames(::_W) = (:producers, :producers)
SL.is_sparse(::_W) = false
SL.is_symmetric(::_W) = false
SL.component(::_W) = TrophicType
IT.define_web_properties(EN, w; depends)
@alias producers.matrix inter_producer.matrix

# Complete after component expansion.
function trigger(nw::ST.Network, md::Model)
    ST.add_subclass!(nw, :producers, :species, md.species.trophic_type .== :producer)
    ST.add_subclass!(nw, :consumers, :species, md.species.trophic_type .== :consumer)
    n = ST.class(nw, :producers) |> length
    ST.add_web!(nw, :inter_producer, (:producers, :producers), ST.FullReflexive(n))
end
CS.add_trigger!([TrophicType], trigger)

end
local TrophicType, _TrophicType # (reassure JuliaLS)
export TrophicType
