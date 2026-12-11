"""
This component is introduced to *not* have the producers/consumers dichotomy
*defined* by the foodweb: bottom species *may* not be producers
(then they're doomed to die), non-bottom species *may* be producers (mixotrophs).
It is convenient to infer that bottom species be all and only producers by default,
but using it as a *definition* breaks trophic type upon extinction
(a consumer does not become a producer because its preys die)
and makes it impossible to represent "doom" and "mixotrophy".
It is a somewhat special component in that it is a node field for class `:species`,
but that field defines further topologic subclasses `:producers` and `:consumers`.
As such, it is readonly of course.
But its blueprints also cannot be targetted to imply the construction of said subclasses
from subclasses fields: *eg.* knowing the number of `<producer:growth>` values
is enough to infer the numbers of producers but not the number of consumers,
thus not the whole `TrophicType` field.
"""
module TrophicTypeDef

using EcologicalNetworksDynamics: Species, _Species
using EcologicalNetworksDynamics.Interface:
    EN, ST, SL, CS, IT, Model, Blueprint, @alias, @bp_construct, BinAdjacency

# Specialize selector for this data type.
const s, S = SL.NodeField(:species, :trophic_type)
SL.name_variants(::S) = (:trophic_type, :trophic_types, :TrophicType, :TrophicTypes, :tt)
SL.type(::S) = Symbol
SL.readonly(::S) = true
IT.early_check(::S, tt) = IT.name_among([:producer, :consumer], tt)

# Define component.
const TrophicType, _TrophicType = IT.define_node_field_component(EN, s)

"""
This unexposed blueprint is useful to infer
that species not appearing in the foodweb are producers.
The adjacency list contained is assumed to come from a Foodweb also about to be expanded.
"""
struct FromTrophicLinks <: Blueprint
    adj::BinAdjacency
end
CS.componentsof(::FromTrophicLinks) = [_TrophicType]
IT.register_blueprint(FromTrophicLinks, "from a foodweb adjacency list"; s,
    implied = [Species])
IT.implied(::S, ::_Species, bp::FromTrophicLinks) = species_from(bp.adj)
species_from(adj::BinAdjacency{Int}) = Species.Number(maximum(IT.all_refs(adj)))
species_from(adj::BinAdjacency{Symbol}) = Species.Names(IT.all_refs(adj))
IT.bp_early_check(bp::FromTrophicLinks) = IT.early_check(first(SL.Web(:trophic)), bp.adj)

# Reorder all refs into the final vector, defaulting to :producer if no link listed.
function IT.expand!(md::Model, ::FromTrophicLinks, adj)
    R = IT.reftype(adj)
    ix = ST.class(md, s).index
    raw = map(ST.ordered(R, ix)) do ref
        if haskey(adj, ref)
            isempty(adj[ref]) ? :producer : :consumer
        else
            :producer # <- The default that all this is for.
        end
    end
    IT.expand!(md, s, raw)
end

# ==========================================================================================
# This defines two actual subclasses of species with their own sets of fields.

depends = (TrophicType,)
const p, P = SL.Class(:producers)
const c, C = SL.Class(:consumers)
# TODO: fix that there is no need for a short prefix for them: subclasses.
SL.name_variants(::P) = (:_, :producer, :producers, :Producer, :Producers)
SL.name_variants(::C) = (:_, :consumer, :consumers, :Consumer, :Consumers)
SL.component(::Union{P,C}) = TrophicType
IT.implied_blueprints(::Union{P,C}) = nothing # Don't imply TrophicType from e.g. Growth.
IT.define_class_properties(EN, p; depends)
IT.define_class_properties(EN, c; depends)

# And a web linking producers together.
const w, W = SL.Web(:inter_producer)
SL.name_variants(::W) = (:inter_producer, :InterProducers)
SL.sidenames(::W) = (:producers, :producers)
SL.is_sparse(::W) = false
SL.is_symmetric(::W) = false
SL.component(::W) = TrophicType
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
