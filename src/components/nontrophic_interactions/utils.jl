"""
Typical setup for a collection of components and blueprints
bringing a new non-trophic layer to the network.
"""
function define_typical_nti(mod::Module, s::SL.Web, p::SL.Web, potential_links::Function)
    # Lazily construct web on first property access.
    decorator(fn) = function decorated(nw::Network, md::Model)
        wp = SL.webname(p)
        if !haskey(nw.webs, wp)
            n = md.species.count
            A = spzeros(Bool, (n, n))
            for (i, j) in potential_links(nw, md)
                A[i, j] = true
            end
            tp = ST.SparseReflexive(A)
            ST.add_web!(nw, SL.webname(p), SL.sidenames(p), tp)
        end
        fn(nw, md)
    end

    IT.define_web_properties(mod, p;
        depends = [EN.Foodweb],
        decorator,
    )

    # The actual topology component brings effective links to the model.
    Topology, _Topology = IT.define_reflexive_web_component(mod, s;
        componentname = :Topology,
        requires = [EN.Foodweb],
    )

end

# This unfortunately has to be extracted from the above
# because julia needs to reach toplevel
function define_nti_web_selectors(s::SL.Web)
    S = typeof(s)
    w = SL.webname(s)
    p, P = SL.Web(Symbol(:potential_, w))
    eval(
        quote
            $SL.is_symmetric(::$S) = false # (= not in the *general* case)
            $SL.is_sparse(::$S) = true
            $SL.name_variants(::$P) =
                Symbol.((:potential_, :Potential), $SL.name_variants($s))
            $SL.component(::$P) = $EN.Foodweb
            $SL.sidenames(::$P) = (:species, :species)
            $SL.is_sparse(::$P) = true
            $SL.is_symmetric(::$P) = false
        end,
    )
    p, P
end

# ==========================================================================================
## XXX: move to 'competition.jl' once ready.
# ==========================================================================================
module Competition

using EcologicalNetworksDynamics.Interface: EN, SL, Network, Model
using EcologicalNetworksDynamics.NontrophicInteractions: Nti

const s, S = SL.Web(:competition)
SL.sidenames(::S) = (:species, :species)
SL.name_variants(::S) = (:competition, :Competition)

"Competition links can only occur between two sessile species (producers)."
function potential_links(::Network, md::Model)
    prods = values(md.producers.parent_index)
    ((i, j) for i in prods, j in prods if i != j) # i <-competes-> j
end

# These two calls could be merged in principle,
# but julia needs to reach toplevel between selectors definitions and web definitions.
const p, P = Nti.define_nti_web_selectors(s) # (obtain 'potential' selectors)
Nti.define_typical_nti(Competition, s, p, potential_links)

const default = (;
    intensity = Nti.multiplex_defaults[:I][:competition],
    functional_form = Nti.multiplex_defaults[:F][:competition],
)

end
export Competition
