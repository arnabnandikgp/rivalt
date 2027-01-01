import PlacementCrossFlag

namespace Program.PlacementCrossSnapshot
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSerialized (slot)
open CollectRows (Book load)
open CollectSite (Site)
open CollectSlot (Mapping)
open CollectRiskFind (locateBoth)

variable {b : Book} {s t : SvmState} {keys : List Key} {risk : Raw} {a : Ptr} {i : Nat}

def marks (b : Book) (i : Nat) (keys : List Key) :=
  (b.keys i).risk :: (b.keys i).state :: keys

def Mapped (b : Book) (s : SvmState) (i : Nat) :=
  Mapping s b.ctx b.p b.c b.m b.xs b.dir i (b.keys i)

/-- Read the host risk row and validate its rates. Pending funding
settlement is a distinct operation and is not required here. -/
structure Quote (b : Book) (i : Nat) (risk : Raw) : Prop where
  hit : RiskWire.lookup b.xs (b.keys i).risk = some risk
  selected : load b i = some (CollectRates.row b.m risk i)
  valid : ActivateBounds.Valid risk

structure Located (b : Book) (s t : SvmState) (i : Nat) (keys : List Key)
    (a : Ptr) (risk : Raw) : Prop where
  effect : CollectView.Effect s t b.ctx 192
  view : CollectView.View t b.ctx b.xs (marks b i keys)
  image : BytesAt t a risk.data
  width : risk.data.length = 243
  low : 0x400000000 ≤ a.toNat

theorem complete (site : Site s b.ctx b.p b.e b.c b.m b.xs keys)
    (space : 192 ≤ s.stackSp.toNat) (map : Mapped b s i)
    (cap : i < 16) (ok : Quote b i risk) :
    ∃ a t, Collect.snapshot b.ctx (slot b.p i) s = .ok a t := by
  have host := ok.selected
  simp [load,Cross.inputs,map.directory,RiskWire.load,Option.bind_eq_some_iff,guard,ok.hit] at host
  obtain ⟨st,one,header,_,link,_⟩ := host
  have valid : CollectPath.Valid b.e st (b.keys i).market := ⟨header,link.1⟩
  obtain ⟨_,_,first⟩ := CollectState.fetch site.view map.runtime (by omega) site.id one
    (map.stateSize _ one)
  obtain ⟨f,t,found⟩ := locateBoth site.view space first valid ok.hit
  obtain ⟨len,_⟩ := map.riskSize _ ok.hit
  have sel := CollectSite.selected site cap map.directory one (map.stateSize _ one) ok.hit len valid found
  have resolution := ((CollectDirectory.read found.op sel _).mp ok.selected).1
  exact ⟨_,_,(CollectConnect.snapshot ..).mpr ⟨resolution,
    (CollectRates.checked sel.dataAt.image.bytes len _).mpr ⟨ok.valid,rfl⟩⟩⟩

theorem committed (site : Site s b.ctx b.p b.e b.c b.m b.xs keys)
    (space : 192 ≤ s.stackSp.toNat) (map : Mapped b s i)
    (cap : i < 16) (op : Collect.snapshot b.ctx (slot b.p i) s = .ok a t) :
    ∃ risk, Quote b i risk ∧ Located b s t i keys a risk := by
  obtain ⟨resolved,check⟩ := (CollectConnect.snapshot ..).mp op
  have loc := resolved
  rw [CollectSelected.split,bind_ok_iff] at loc
  obtain ⟨f,u,start,_⟩ := loc
  cases one : RiskWire.lookup b.xs (b.keys i).state with
  | none =>
    obtain ⟨_,err,_⟩ := CollectSequence.stateMissing site.view map.runtime (by omega) one
    rw [err] at start;contradiction
  | some st =>
    obtain ⟨_,_,first⟩ := CollectState.fetch site.view map.runtime (by omega) site.id one
      (map.stateSize _ one)
    have valid := CollectState.valid first start
    cases two : RiskWire.lookup b.xs (b.keys i).risk with
    | none =>
      obtain ⟨_,err,_⟩ := CollectRiskFind.absent site.view space first valid two
      rw [err] at start;contradiction
    | some risk =>
      obtain ⟨g,v,found⟩ := locateBoth site.view space first valid two
      obtain ⟨len,canonical⟩ := map.riskSize _ two
      have sel := CollectSite.selected site cap map.directory one (map.stateSize _ one) two len valid found
      obtain ⟨_,rfl,rfl⟩ := (CollectDirectory.resolved found.op sel _ _).mp resolved
      have im := sel.dataAt.image.bytes
      exact ⟨risk,⟨two,(CollectDirectory.read found.op sel _).mpr ⟨resolved,canonical,rfl⟩,
        ((CollectRates.checked im len _).mp check).1⟩,
        ⟨found.effect,found.view,im,len,found.risk.above⟩⟩

theorem missing (site : Site s b.ctx b.p b.e b.c b.m b.xs keys)
    (space : 192 ≤ s.stackSp.toNat) (map : Mapped b s i)
    (miss : RiskWire.lookup b.xs (b.keys i).state = none) :
    ∃ t, Collect.snapshot b.ctx (slot b.p i) s = .err 6027 t ∧ GovernInput.Frame s t 152 := by
  obtain ⟨t,err,fr⟩ := CollectSequence.stateMissing site.view map.runtime (by omega) miss
  refine ⟨t,?_,fr⟩
  rw [CollectWalk.snapshot,CollectSelected.split,CollectSequence.refused
    (CollectSequence.refused err _)]

end Program.PlacementCrossSnapshot
