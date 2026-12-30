import LaneCashInspect

namespace Program.LaneCashWidths
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open Governance (Env)
open Portfolio (Row)
open CollectSelected (Found locate inspect)
open AccountView (dataPtr)
open CollectSequence (bind refused)
open CollectTable (input)
open CollectRiskFind (Located)
open LaneCashSite (Site)
open LaneCashProbe (reject absent)
open LaneCashMissing (Denied)
variable {s t u : SvmState} {ctx ip : Ptr} {e : Env} {a : Accounts} {x : Row} {rows : List Raw}
    {older : List Key} {st price : Raw} {keys : RiskWire.Keys} {f : Found}

theorem fits {acc : Ptr} (im : GovernInput.Image (input s) acc st) :
    st.data.length < 2^64 := by
  have above : 0x400000000 ≤ (dataPtr acc).toNat := im.above
  have endAt := im.bytes.fits
  omega

theorem state (h : Site s ctx ip rows older e a keys)
    (one : RiskWire.lookup rows keys.state = some st) (bad : st.data.length ≠ 51) :
    Denied s ctx ip e a rows := by
  have v := h.view
  have low := v.lo
  have high := v.hi
  have room := h.room
  obtain ⟨t,start,fr,_⟩ := CollectMarket.returned (by omega) h.answers.market
  have level := fr.level
  obtain ⟨acc,u,op,im,_,eff⟩ := CollectVisit.visit (CollectView.advance v fr)
    (by omega) (h.answers.stateKey t start) one
  have depth := eff.level
  have no : ∀ x, CollectPath.state acc (s.readU64 ctx) (CollectMarket.buffer s) u ≠ .ok x u := by
    intro x ok
    rw [CollectPath.state,bind_ok_iff] at ok
    obtain ⟨_,_,record,_⟩ := ok
    exact bad (LaneCashSchema.size (CollectTable.image im (by omega)) (fits im) record)
  obtain ⟨code,fail⟩ := reject (LaneCashProbe.state _ _ _) no
  have err : locate ctx (ip+53) s = .err code u := by
    rw [CollectSequence.stages start op,CollectPath.finish,refused fail]
  refine ⟨?_,code,u,absent err,eff.trace.trans fr.trace⟩
  rintro ⟨_,_,ok,_⟩
  obtain ⟨_,_,found,_,valid⟩ := LaneCashOracle.ready h.derived ok
  rw [one] at found
  cases found
  have schema := valid.1
  simp only [RiskWire.schema,Bool.and_eq_true,beq_iff_eq] at schema
  grind

theorem riskSize (h : Site s ctx ip rows older e a keys)
    (one : RiskWire.lookup rows keys.state = some st)
    (two : RiskWire.lookup rows keys.risk = some price)
    (found : Located s t ctx (ip+53) f keys rows older st price)
    (bad : price.data.length ≠ 243) : Denied s ctx ip e a rows := by
  have no : ∀ x, inspect ctx (ip+53) f t ≠ .ok x t := by
    intro x ok
    rw [inspect,bind_ok_iff] at ok
    obtain ⟨_,_,record,_⟩ := ok
    have lo := found.view.lo
    have hi := found.view.hi
    exact bad (LaneCashSchema.size (CollectTable.image found.risk (by omega)) (fits found.risk) record)
  obtain ⟨code,fail⟩ := reject (LaneCashProbe.inspectRisk _ _ _) no
  have err : CollectWalk.resolve ctx (ip+53) s = .err code t := by
    rw [CollectSelected.split,bind found.op,fail]
  refine ⟨?_,code,t,?_,found.effect.trace⟩
  · rintro ⟨_,_,ok,_⟩
    have valid := ((LaneCashOracle.host h.derived one two).mp ok).2.1.1
    exact bad ((CollectSelected.header _ _).mpr valid).2.2.1
  · rw [CollectWalk.snapshot,refused err]

end Program.LaneCashWidths
