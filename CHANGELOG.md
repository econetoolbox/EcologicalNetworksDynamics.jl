# v0.3.x

# New

- All `<class>`es like `species`, `producers`, `consumers`, `nutrients`, *etc.*
  now have the same standard properties available:
  - `model.<class>.number`: class size = number of nodes in the class.
  - `model.<class>.names`: class node labels in canonical (=original) order.
  - `model.<class>.index`: map labels to local class indices.
  - `model.<class>.mask`:
    view into underlying sparse restrictions from parent class.

- All `<web>`s like `trophic`, `herbivory`, `carnivory` *etc.*
  now have the same standard properties available:
  - `model.<web>.matrix` or `model.<web>.mask`:
    view into underlying sparse topology.
  - `model.<web>.n_links` or `model.<web>.n_edges`:
    number of links/edges in the web.

- Extract regular vectors/matrices from views into a model `m`
  with `extract` *e.g.*
  `extract(m.A)`, `extract(m.M)`, `extract(m.species.names)` *etc.*

- Views now cover a larger surface of the abstract array interface, *e.g.*:
  ```jl
  model.body_mass[model.body_mass .> 5] # Index with boolean masks to filter.
  model.body_mass[[2, 5, 6]] # Only select the given species.
  model.body_mass[[:b, :e, :f]] # Use node labels instead.
  ```

- Field mutation now works as expected with "reassignment-like" syntax. *E.g.*:
  ```jl
  model.body_mass = [4, 5, 6] # Replace all values.
  model.body_mass = [:b => 7, :c => 8] # Replace the given values.
  ```
  Careful: the above results in *values replacement* within internal storage,
  departing from traditional Julia field assignment semantics for this syntax.
  In particular `model.body_mass` does *not* become an alias for the RHS input.

- `TrophicType` is now a node field on its own, specifying which species are
  `:producer`s or `:consumer`s. It is still implied the foodweb:
  ```
  m = Model(Foodweb([:a => [:b, :c]]))
  m.species.trophic_type == [:consumer, :producer, :producer]
  ```
  But it is not *defined* by the foodweb anymore, resulting in that a consumer
  with all preys becoming extinct does not "become a producer".
  You can also use it to explicitly model predators with a growth rate:
  ```
  m = Model(TrophicType(:producer), Foodweb([:a => [:b]]))
  m.species.trophic_type == [:producer, :producer]
  m.trophic.matrix == [0 1; 0 0]
  ```

- NTI can now depart from flat/uniform intensity,
  with independent values on every edge, fixing the longstanding #82.
  ```jl
  Model(
    Species("ab"), Foodweb([]),
    Nti.Competition.Intensity([0 3; 2 0]),
  ).competition.intensity # Two different values.
  ```

- TODO: construct blueprints from model
  *e.g.* `BodyMass(m), BodyMass.Raw(m), BodyMass.Map(m)` etc.

# Breaking

- Subclasses of nodes are now classes of their own right,
  and their corresponding fields are accordingly __dense__ within local index.
  This means that raw blueprints to construct them expect dense
  collections with one value per node in the subclass:
  no need to fill it up with zeros. For instance:
  ```julia
  m = Model(Foodweb([:a => :b, :c => :d]), GrowthRate([5, 8])) # Only 2 producers.
  ```
  This also means that views into these fields are dense.
  ```julia
  m.growth_rate # Dense view: [5.0, 8.0].
  ```
  Extract the corresponding legacy sparse view by explicitly requesting it:
  ```julia
  spextract(m.growth_rate) # Sparse view: [·, 5.0, ·, 8.0].
  ```
  In particular, the following legacy input format for `K` won't work anymore:
  ```julia
  K = CarryingCapacity([nothing, 8.0, nothing, 5.0]) # Won't work.
  K = CarryingCapacity([8, 5]) # Do this instead.
  m.K # Dense view: [8.0, 5.0].
  spextract(m.K) # Sparse view: [·, 5.0, ·, 8.0].
  ```

- `Raw` blueprint for edge fields now expect a dense *vector* or raw values.
  If you want to input a matrix instead. Use the `Matrix` blueprint.
  ```julia
  Efficiency.Raw([4, 5, 6]) # 3 values for a model with 3 trophic links.
  Efficiency.Matrix([0 4 0; 5 0 0; 6 0 0]) # Matrix input version equivalent.
  ```
  Note that the generic constructor with component call still works as expected.
  ```julia
  Efficiency([4, 5, 6])             # Raw values input.
  Efficiency([0 4 0; 5 0 0; 6 0 0]) # Matrix input.
  ```

- "Embedded" blueprints and their "brought" fields are no more.
  They can now only be implied instead.
  TODO: figure resulting interface change and attempt to keep ergonomics.

- Class fields property accesses become namespaced by the class name:
  ```julia
  # Cannot name field directly.
  m.body_mass # Removed.
  m.carrying_capacity # Removed.
  # Prefix with the corresponding class instead:
  m.species.body_mass # Ok.
  m.producers.carrying_capacity # Ok.
  ```
  This is to clear up global namespace and ease future components introduction.
  Note that *some* fields may be aliased at toplevel for convenience
  provided they are documentedly common enough, *e.g.*:
  ```julia
  # Convenience toplevel alias.
  m.M == m.species.body_mass
  m.K == m.producers.carrying_capacity
  ```
  The same also happens for edge fields.
  ```julia
  # Removed.
  m.efficiency
  m.consumers_preferences
  # Ok.
  m.trophic.efficiency
  m.trophic.consumer_preference
  # Aliases.
  m.e == m.trophic.efficiency
  m.w == m.consumers.preference == m.trophic.consumer_preference
  ```

- The above enforcement of context enables the shortening of names like
  `GrowthRate` into `Growth`. This new alias is also available.
  ```julia
  m.r == m.producers.growth
  ```

- `model.trophic.levels` becomes `model.trophic.level` for consistency with
  other node properties being named with singular form.

- `model.trophic.herbivory_matrix` becomes `model.trophic.herbivory.matrix`
  or just `model.herbivory.matrix`,
  with other standard web properties namespaced within `model.herbivory`,
  and aliased to `model.trophic.herbivory`.
  The same goes for `carnivory`.

- A bunch of redundant properties and methods are dropped
  in favour of raw `model.<class>.index`, `model.<class>.names`
  and `model.<class>.mask` views:
  - `is_<class>(model, i)` methods are dropped.
  - `model.<class>.label` property is dropped.
  - `model.<class>_<sparse|dense>_index` are dropped.

- Operating on slices from views now requires the broadcast operator:
  - `model.M[2:3] *= 10` used to work, but is not supported anymore.
  - `model.M[2:3] .*= 10` continues to work.

- Cannot create species blueprints from an index anymore,
  so `Species(Dict([:a => 1, :b => 2]))` stops working.
  But any iterator is accepted now like `Species("sp_$i" for i in 1:5)`.

- `model.producers.matrix` is not a fundamental web anymore,
  because it is nothing but a sparse perspective of an underlying web
  that is *dense* within producers, viewed from the super class of all species.
  TODO: feature a simple way to reconstruct the sparse matrix if needed.
  TODO: feature a simple way to (pre?)process sparse input for blueprints
  of this kind, *eg.* ProducersCompetition?

- `Efficiency(:Miele2019; kwargs...)`, `ConsumerPreference(:homogeneous)` *etc.*
  are replaced by the less-magic
  `Efficiency.Miele2019(; kwargs...)`, `ConsumerPreference.Homogeneous()` *etc.*
  TODO: also `BodyMass(; Z = 1)` should become `BodyMass.Z(1)`.

# Bugfixes

- Protect against obtaining meaninglessly "symmetric" NTI layers
  over fundamentally non-symmetric relations. For instance,
  the following would not work anymore:
  ```jl
  Model(
    Foodweb([:a => (:b, :c), :d => (:b, :e)]),
    Nti.Facilitation.Topology(; L = 4, sym = true), # `sym` not configurable anymore..
  ).facilitation.links.matrix # .. because it would make this meaninglessly symmetric.
  ```
- Fix world count in Framework `@conflicts` macro with Julia 1.12.

# v0.3.1

## New feature

Edges adjacency specifications could already be grouped by targets:
```julia
Foodweb([:a => (:b, :c)]) # ":a eats :b and :c"
```
Now they can also be grouped by *sources*: [#167]
```julia
Foodweb([(:a, :b) => :c]) # ":a and :b eat :c"
```
You can mix and match both styles, grouping any kind of iterable:
```julia
Foodweb([
  (:a, :b) => :c,       # ":a and :b eat :c" (group with a tuple)
  :c => [:d, :e, :f],   # ":c eats :d, :e and :f" (group with a vector)
  [:f, :g] => [:a, :b], # ":f and :g eat :a and :b"
])
```
This also works when edges carry *values*:
```julia
Model(
  Species([Symbol(c) for c in "abcdefghij"]),
  Foodweb([]),
  ProducersCompetition([
    # Bulk setting with values grouped on the target side.
    :a => [(:b, :c) => 0.5, :d => 0.7],
    # Group with values on the source side and without values on the target side.
    [:e => 0.1, (:f, :g) => 0.9] => [:h, :i, :j],
    # Final tweaks.
    :e => (:b => 0.4), # Value on the target side.
    (:h => 0.8) => :a, # Value on the source side.
  ]),
).producers.competition.matrix
# 10×10 EcologicalNetworksDynamics.ProducersCompetitionMatrix with 12 stored entries:
#   ⋅   0.5  0.5  0.7   ⋅    ⋅    ⋅    ⋅    ⋅    ⋅
#   ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅
#   ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅
#   ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅
#   ⋅    0.4  ⋅    ⋅    ⋅    ⋅    ⋅   0.1  0.1  0.1
#   ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅   0.9  0.9  0.9
#   ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅   0.9  0.9  0.9
#   0.8  ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅
#   ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅
#   ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅    ⋅
```

Properties can now be used to set all values at once:
```julia
m = Model(Foodweb([(:a, :b) => :c]), BodyMass(; Z=2))
m.M = [1, 2, 3] # Reset all values.
m.M = [:a => 3, :b => 2, :c => 1] # Map-form allowed.
m.M = 5 # Allowed at least for component with a .Flat blueprint.
```

The 'number' of nodes in a(ny) class is now also available as 'count'.
```julia
@test m.species.count == m.species.number
@test m.producers.count == m.producers.number
@test m.nutrients.count == m.nutrients.number
```

TODO: extract adjacency lists with *e.g.* `m.trophic.adjacency`.

Temperature can now be set using standard Celcius unit:
*e.g.* `Temperature(; celc = 20)`.

Introduce a proper `Mobility` component to build `AttackRate.Miele2019` upon.
This defaults to *producers* being considered `:sessile`
and *consumers* being considered `:mobile` as before,
but it may be used to explicitly choose mobility independent of the foodweb.

## Improvements

- Improved display for sparse graph data views (see example above).

- Producers competition links are now reified as edges ([#180]).
  This has two minor breaking consequences:
  - __Breaking (minor)__: `producers.competition`
    is now split into `.matrix` and `.mask` (see example above).
  - __Breaking (minor)__: producers competition rates
    cannot be modified anymore outside the corresponding edges mask
    (*i.e.* dots in the above example will remain 'zeros' forever
     once added to the model).

## Bugfixes

- Topology: isolated producers with selfing edges were not considered isolated.
  Now they are: [#180].

- Following hint in [#182],
  forbid the use of pairs as grouping iterables in adjacency input.
  The following now is an error:
  ```julia-repl
  julia> Foodweb([:a => :b => :c]) # /!\ Confusing.
  ERROR: ...
  caused by: ArgumentError: The pair at [1][right] is just considered an
  iterable in this context, which may be confusing. Consider using an explicit
  vector instead like [:b, :c].

  julia> Foodweb([:a => (:b, :c)]) # Equivalent but less confusing.
  julia> Foodweb([:a => :b, :b => :c]) # What you were possibly meaning.
  ```
  Although this is technically __breaking__, we consider it a semantic bugfix.

## Internal improvements

- The new `./compat/` folder contains and documents all the logic associated
  with the dependencies handling for the project ([#172]).
  Introduce three flavours for testing:
  - `lower`: test with the lowest compatibility bounds claimed by `[compat]`.
  - `pinned`: test within the frozen environment wherein tests passed once.
  - `latest`: test with latest compatible versions,
              checking for latest incompatible versions.

- Internals have been made compatible with Jacobian computation with autograd
  for companion package [EcoNetPostProcessing.jl]: [#179].

[#167]: https://github.com/econetoolbox/EcologicalNetworksDynamics.jl/pull/167
[#172]: https://github.com/econetoolbox/EcologicalNetworksDynamics.jl/pull/172
[#179]: https://github.com/econetoolbox/EcologicalNetworksDynamics.jl/pull/179
[#180]: https://github.com/econetoolbox/EcologicalNetworksDynamics.jl/issues/180
[#182]: https://github.com/econetoolbox/EcologicalNetworksDynamics.jl/issues/182
[EcoNetPostProcessing.jl]: https://econetoolbox.github.io/EcoNetPostProcessing.jl/dev/

# v0.3.0 Upgrade Blueprint/Components Framework

## Breaking changes (minor)

- Components and blueprints are now two separate type hierachies.
  ```julia-repl
  julia> Foodweb # The component.
  Foodweb (component for <internals>, expandable from:
    Matrix: boolean matrix of trophic links,
    Adjacency: adjacency list of trophic links,
  )
  julia> typeof(Foodweb)
  <Foodweb> (component type EcologicalNetworksDynamics._Foodweb)

  julia> fw = Foodweb.Adjacency([:a => :b]) # A blueprint for this component.
  blueprint for <Foodweb>: Adjacency {
    A: {a: {b}},
    species: <implied blueprint for <Species>>,
  }
  julia> typeof(fw)
  Foodweb_.Adjacency (blueprint type for System{<internals>})
  julia> fw isa Foodweb
  false
  julia> fw isa Foodweb.Adjacency
  true
  ```

- Components are singletons types
  whose fields are blueprint types expanding into themselves.
  ```julia
  Species        # The component.
  Species.Names  # A blueprint to expand from a list of names.
  Species.Number # A blueprint to expand from a species count.
  ```

- Components can be directly called
  to transfer input to correct blueprint constructors
  ```julia-repl
  julia> Species(5) isa Species.Number
  true
  julia> Species(["a", "b", "c"]) isa Species.Names
  true
  ```

  This comes with minor incompatible changes
  to the available set of blueprint constructor methods.
  For instance the redundant form
  `BodyMass(M = [1, 2])` is not supported anymore,
  but `BodyMass([1, 2])` does the same
  and `BodyMass(Z = 1.5)` still works as expected.

- Model properties are now typically namespaced to ease future extensions.
  Equivalent `get_*` and `set_*!` methods may still exist
  but they are no longer exposed or recommended:
  use direct property accesses instead.
  ```julia-repl
  julia> m = Model(Foodweb([:a => [:b, :c]]));
  julia> m.species # The namespace.
  Property space for '<internals>': .species
    .index
    .richness
    .label
    .names
    .number
  julia> m.species.number # (no more `m.n_species` or `get_n_species(m)`)
  3

  julia> m.trophic # Another namespace.
  Property space for '<internals>': .trophic
    .levels
    .n_links
    .matrix
    .herbivory_matrix
    .carnivory_matrix
    .A
  julia> m.trophic.matrix
  3×3 EcologicalNetworksDynamics.TrophicMatrix:
   0  1  1
   0  0  0
   0  0  0
  ```

- Some property names have changed. The following list is not exhaustive,
  but new names can easily be discovered using REPL autocompletion
  or the `properties(m)` and `properties(m.prop)` methods:
  - `model.trophic_links` becomes `model.trophic.matrix`,
    because it does yield a matrix and not some collection of "links".
    The alias `model.A` is still available.
  - Likewise,
    `model.herbivorous_links` becomes `model.trophic.herbivory_matrix` *etc.*
  - Akward plurals like `model.body_masses` and `model.metabolic_classes`
    become `model.body_mass` and `model.metabolic_class`.

- Julia allows linear indexing into 2D structures,
  but the package chooses instead to consider this a semantic flaw:
  ```julia-repl
  julia> m = Model(
             Foodweb([:a => [:b, :c], :b => [:c, :d]]),
             Efficiency(:Miele2019; e_herbivorous = .1, e_carnivorous = .2),
         );
         m.e[5]
  ERROR: View error (EcologicalNetworksDynamics.EfficiencyRates):
  Edges data are 2-dimensional:
  cannot access trophic link data values with 1 index: [5].
  ```

## New features

- Colored console display.
  ```julia-repl
  julia> NutrientIntake() # (won't work in a .md file: try in your REPL)
  blueprint for <NutrientIntake>: NutrientIntake_ {
    r: <embedded blueprint for <GrowthRate>: Allometric {
      allometry: Allometry(p: (a: 1.0, b: -0.25), i: (), e: ()),
    }>,
    nodes: <embedded blueprint for <Nodes>: PerProducer {
      n: 1,
    }>,
    turnover: <embedded blueprint for <Turnover>: Flat {
      t: 0.25,
    }>,
    supply: <embedded blueprint for <Supply>: Flat {
      s: 4.0,
    }>,
    concentration: <embedded blueprint for <Concentration>: Flat {
      c: 0.5,
    }>,
    half_saturation: <embedded blueprint for <HalfSaturation>: Flat {
      h: 0.15,
    }>,
  }
  ```

- Model properties available with `<tab>`-completion within the REPL.
  ```julia-repl
  julia> m = Model(Foodweb([:a => [:b, :c]]));
  julia> m.trop|<tab> # -> m.trophic|
  julia> m.trophic.|<tab>
  A                 carnivory_matrix
  herbivory_matrix  levels
  matrix            n_links
  ```

- Every blueprint *brought* by another is available as a brought field
  to be either *embedded*, *implied* or *unbrought*:
  ```julia-repl
  julia> fw = Foodweb.Matrix([0 0; 1 0]) # Implied (brought if missing).
  blueprint for <Foodweb>: Matrix {
    A: 1 trophic link,
    species: <implied blueprint for <Species>>,
  }
  julia> fw.species = [:a, :b]; # Embedded (brought, erroring if already present).
         fw
  blueprint for <Foodweb>: Matrix {
    A: 1 trophic link,
    species: <embedded blueprint for <Species>: Names {
      names: [:a, :b],
    }>,
  }
  julia> fw.species = nothing; # Unbrought (error if missing).
         fw
  blueprint for <Foodweb>: Matrix {
    A: 1 trophic link,
    species: <no blueprint brought>,
  }
  ```

- Every "leaf" "geometrical" model property *i.e.* a property whose futher
  model topology does not depend on or is not planned to depend on
  is now writeable.
  ```julia-repl
  julia> m = Model(fw, BodyMass(2));
         m.M[1] *= 10;
         m.M == [20, 2]
  true
  ```

- Values are checked prior to expansion:
  ```julia-repl
  julia> m = Model(fw, Efficiency(1.5))
  ERROR: Blueprint value cannot be expanded:
    Not a value within [0, 1]: e = 1.5.
  ```

- Efficiency from a matrix implies a Foodweb.
  ```julia-repl
  julia> e = 0.5;
         m = Model(Efficiency([
            0 e e
            0 0 e
            e 0 0
         ]));
         has_component(m, Foodweb)
  true
  julia> m.A
  3×3 EcologicalNetworksDynamics.TrophicMatrix:
   0  1  1
   0  0  1
   1  0  0
  ```

- Aggregated blueprints expansion is now clever enough
  to not error if two brought blueprints would bring the same component:
  ```julia-repl
  julia> base = Model(
             Foodweb([:a => :b]),
             BodyMass(1),
             MetabolicClass(:all_invertebrates),
         )
         ni = NutrientIntake(nodes = 2; supply = [1, 2], turnover = [1, 2]);
         # 3 different specifications of Nutrients.Nodes.
  julia> ni.nodes
  <embedded blueprint for <Nutrients.Nodes>: Number {
    n: 2,
  }>
  julia> ni.supply.nutrients
  <implied blueprint for <Nutrients.Nodes>>
  julia> ni.turnover.nutrients
  <implied blueprint for <Nutrients.Nodes>>
  julia> base + ni; # But this still works fine.
  ```

- Aggregated blueprints expansion is now clever enough
  to correctly figure a correct expansion order among brought blueprints:
  ```julia-repl
  julia> ni = NutrientIntake(; turnover = [1, 2]);
  julia> base + ni; # `ni.turnover.nutrients` is expanded before `ni.supply`.
  ```
# v0.2.1

🚨 Quick patch to fix [#171]:
- Bump requirement from `DiffEqCallbacks v3.4` to `v4.0`.
- Fix a few tests broken under Julia 11.

[#171]: https://github.com/econetoolbox/EcologicalNetworksDynamics.jl/issues/171

# v0.2.0 First Release

Introduce `EcologicalNetworksDynamics.jl`, '
improving over previous code known as `BEFWM.jl`, '
then polished from `BEFWM2.jl`.

No particular notes: [documentation] constitutes the starting point: welcome :)

We are very excited and happy to release.
It has been a pleasant work so far, and there is stil much to come. Enjoy!

[documentation]: https://beckslab.github.io/EcologicalNetworksDynamics.jl/
