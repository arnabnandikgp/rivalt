import CollectProgress

namespace Program.CollectSlot
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput
open CollectTable
open CollectView
open CollectVisit CollectSelected Governance
open CollectPath
open CollectSequence
open CollectState
open CollectRiskFind CollectSerialized CollectPortfolio
open CollectSite Portfolio WideMemory
open WideDivide (pack)
open CollectProgress

/-! Compare a complete preparation with the host loader. Missing keys
are allowed. Existing records have fixed layouts and a canonical flag. -/
variable {s t y : SvmState} {ctx p r : Ptr} {f : Found} {keys : RiskWire.Keys}
    {e : Env} {c : Context} {m st risk : Raw} {xs : List Raw} {used : List Key}
    {dir : RiskWire.Directory} {i n : Nat} {z : Sums}

structure Mapping (s : SvmState) (ctx p : Ptr) (c : Context) (m : Raw) (xs : List Raw)
    (dir : RiskWire.Directory) (i : Nat) (keys : RiskWire.Keys) : Prop where
  directory : dir c.domainId (RiskWire.marketAt m i) = some keys
  runtime : Addresses s ctx (slot p i) keys
  stateSize : ∀ a, RiskWire.lookup xs keys.state = some a → a.data.length = 51
  riskSize : ∀ a, RiskWire.lookup xs keys.risk = some a → a.data.length = 243 ∧ byte a 242 ≤ 1

def Good (e : Env) (dir : RiskWire.Directory) (c : Context) (m : Raw) (xs : List Raw)
    (i : Nat) (x : Row) :=
  Cross.inputs e.runtime dir e.clock c m xs i = some x ∧ Portfolio.valid x = true

theorem required (ok : Collect.prepare ctx p r s = .ok () y) :
    ∃ f t, locate ctx p s = .ok f t := by
  obtain ⟨a,u,_,op,_⟩ := (CollectConnect.success _ _ _ _ _).mp ok
  rw [CollectSelected.split,bind_ok_iff] at op
  obtain ⟨f,t,start,_⟩ := op
  exact ⟨f,t,start⟩

theorem inputs {x : Row} (h : Mapping s ctx p c m xs dir i keys)
    (ok : Good e dir c m xs i x) :
    ∃ st risk, RiskWire.lookup xs keys.state = some st ∧
      RiskWire.lookup xs keys.risk = some risk ∧ Valid e st keys.market := by
  have host := ok.1
  simp [Cross.inputs,h.directory,RiskWire.load,Option.bind_eq_some_iff,guard] at host
  obtain ⟨st,one,risk,two,header,_,link,_⟩ := host
  exact ⟨st,risk,one,two,header,link.1⟩

theorem checked (site : Site s ctx p e c m xs used) (space : RowSpace s ctx r z)
    (map : Mapping s ctx p c m xs dir i keys) (cap : i < 16)
    (prefixBound : Bounded z n) (small : n < 16) :
    FundSpec.Spec s (Collect.prepare ctx (slot p i) r)
      (∃ x, Good e dir c m xs i x)
      (fun y => ∃ x, Good e dir c m xs i x ∧ Step s y ctx p r e c m xs used keys z x) := by
  have room := space.room
  have lookup {st risk : Raw} (one : RiskWire.lookup xs keys.state = some st)
      (two : RiskWire.lookup xs keys.risk = some risk) (ok : Valid e st keys.market) :
      ∃ f t, Located s t ctx (slot p i) f keys xs used st risk := by
    obtain ⟨_,_,a⟩ := fetch site.view map.runtime (by omega) site.id one (map.stateSize _ one)
    exact locateBoth site.view (by omega) a ok two
  constructor
  · rintro ⟨x,hx⟩
    obtain ⟨st,risk,one,two,valid⟩ := inputs map hx
    obtain ⟨f,t,found⟩ := lookup one two valid
    obtain ⟨rl,flag⟩ := map.riskSize _ two
    have sel := CollectSite.selected site cap map.directory one (map.stateSize _ one) two rl valid found
    have spec := CollectDirectory.prepared found.op sel (startRow site space found rl)
      cap prefixBound small flag
    exact spec.complete ⟨x,hx⟩
  · intro y op
    obtain ⟨f,t,loc⟩ := required op
    cases one : RiskWire.lookup xs keys.state with
    | none =>
      obtain ⟨_,err,_⟩ := stateMissing site.view map.runtime (by omega) one
      rw [err] at loc;contradiction
    | some st =>
      obtain ⟨_,_,a⟩ := fetch site.view map.runtime (by omega) site.id one (map.stateSize _ one)
      have valid := CollectState.valid a loc
      cases two : RiskWire.lookup xs keys.risk with
      | none =>
        obtain ⟨_,err,_⟩ := absent site.view (by omega) a valid two
        rw [err] at loc;contradiction
      | some risk =>
        obtain ⟨f',t',found⟩ := locateBoth site.view (by omega) a valid two
        obtain ⟨rl,flag⟩ := map.riskSize _ two
        have sel := CollectSite.selected site cap map.directory one (map.stateSize _ one) two rl valid found
        have spec := CollectDirectory.prepared found.op sel (startRow site space found rl)
          cap prefixBound small flag
        obtain ⟨⟨x,read,v⟩,out⟩ := spec.committed op
        have eq := ((CollectDirectory.host sel x).mp read).2.2
        subst x
        exact ⟨⟨_,read,v⟩,_,⟨read,v⟩,CollectProgress.row site space found out⟩

end Program.CollectSlot
