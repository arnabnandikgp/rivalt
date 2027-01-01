import CancelSoloRule

namespace Program.CancelSoloLookup
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open AccountView (keyPtr dataPtr)
open CollectSequence (bind refused Addresses)
open CollectView (View Effect)
open CollectSelected (Found locate inspect)
open CollectRiskFind (Located)
open CollectTable (input)
open Portfolio (Row)
variable {s t u v w z : SvmState} {ctx a p risk buf : Ptr} {f : Found} {used : List Key}
    {price st : Raw}
open CancelSoloRule (Request Quote Site Eligible Trigger cash reserved mid row)
variable {r : Request}

variable (h : Site r s ctx p used)
include h

theorem stateWidth (one : RiskWire.lookup r.extra r.keys.state = some st)
    (ok : locate ctx (p+53) s = .ok f v) : st.data.length = 51 := by
  have low := h.view.lo
  have high := h.view.hi
  have room := h.room
  obtain ⟨t,start,fr,_⟩ := CollectMarket.returned (by omega) h.answers.market
  have level := fr.level
  obtain ⟨acc,u,op,im,_,eff⟩ := CollectVisit.visit (CollectView.advance h.view fr)
    (by omega) (h.answers.stateKey t start) one
  have depth := eff.level
  rw [CollectSequence.stages start op] at ok
  obtain ⟨_,check⟩ := CollectSequence.necessary ok
  rw [CollectPath.state,bind_ok_iff] at check
  obtain ⟨_,_,record,_⟩ := check
  exact LaneCashSchema.size (CollectTable.image im (by omega)) (LaneCashWidths.fits im) record

theorem committed (ok : Collect.snapshot ctx (p+53) s = .ok a t) :
    ∃ st price f, Quote r st price ∧
      Located s t ctx (p+53) f r.keys r.extra used st price ∧ a = dataPtr f.risk := by
  obtain ⟨resolved,rates⟩ := (CollectConnect.snapshot ..).mp ok
  rw [CollectSelected.split,bind_ok_iff] at resolved
  obtain ⟨f,v,found,pass⟩ := resolved
  obtain ⟨rfl,rfl⟩ := PlacementIndividualAliasSnapshot.inspected pass
  have room := h.room
  cases one : RiskWire.lookup r.extra r.keys.state with
  | none =>
    obtain ⟨_,err,_⟩ := CollectSequence.stateMissing h.view h.answers (by omega) one
    rw [err] at found
    contradiction
  | some st =>
    have sl := stateWidth h one found
    obtain ⟨_,_,first⟩ := CollectState.fetch h.view h.answers (by omega) h.id one sl
    have valid := CollectState.valid first found
    cases two : RiskWire.lookup r.extra r.keys.risk with
    | none =>
      obtain ⟨_,err,_⟩ := CollectRiskFind.absent h.view room first valid two
      rw [err] at found
      contradiction
    | some price =>
      obtain ⟨g,u,located⟩ := CollectRiskFind.locateBoth h.view room first valid two
      rw [located.op] at found
      cases found
      have width : price.data.length = 243 := by
        rw [inspect,bind_ok_iff] at pass
        obtain ⟨_,_,record,_⟩ := pass
        have lo := located.view.lo
        have hi := located.view.hi
        exact LaneCashSchema.size (CollectTable.image located.risk (by omega))
          (LaneCashWidths.fits located.risk) record
      have im := CancelSoloRule.selection h located sl width
      exact ⟨st,price,_,⟨one,sl,valid,two,width,((CollectSelected.checked im _ _).mp pass).1,
        ((CollectRates.checked im.image.bytes width _).mp rates).1⟩,located,rfl⟩

theorem complete (good : Quote r st price) :
    ∃ t f, Located s t ctx (p+53) f r.keys r.extra used st price ∧
      Collect.snapshot ctx (p+53) s = .ok (dataPtr f.risk) t := by
  have room := h.room
  obtain ⟨_,_,first⟩ := CollectState.fetch h.view h.answers (by omega) h.id good.state good.stateSize
  obtain ⟨f,t,located⟩ := CollectRiskFind.locateBoth h.view room first good.valid good.risk
  have im := CancelSoloRule.selection h located good.stateSize good.width
  refine ⟨t,f,located,(CollectConnect.snapshot ..).mpr ⟨?_,
    (CollectRates.checked im.image.bytes good.width _).mpr ⟨good.rates,rfl⟩⟩⟩
  rw [CollectSelected.split,bind located.op]
  exact (CollectSelected.checked im _ _).mpr ⟨good.market,rfl,rfl⟩

end Program.CancelSoloLookup
