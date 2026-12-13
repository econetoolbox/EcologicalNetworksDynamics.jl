"""
Typical setup for a collection of components and blueprints
bringing a new non-trophic layer to the network.
"""
function define_typical_nti(mod::Module, s::SL.Web)
    S = typeof(s)

    w = SL.webname(s)
    eval(quote
        SL.is_symmetric(::$S) = false # (= not in the *general* case)
        SL.is_sparse(::$S) = true
    end)

    Topology, _Topology = IT.define_reflexive_web_component(mod, s;
        componentname = :Topology,
        requires = [EN.Foodweb],
    )

end

# ==========================================================================================
## XXX: move to 'competition.jl' once ready.
# ==========================================================================================
module Competition

using EcologicalNetworksDynamics.Interface: SL
using EcologicalNetworksDynamics.NontrophicInteractions: Nti

const s, S = SL.Web(:competition)
SL.sidenames(::S) = (:species, :species)
SL.name_variants(::S) = (:competition_topology, :CompetitionTopology)

Nti.define_typical_nti(Competition, s)

const default = (;
    intensity = Nti.multiplex_defaults[:I][:competition],
    functional_form = Nti.multiplex_defaults[:F][:competition],
)

end
export Competition
