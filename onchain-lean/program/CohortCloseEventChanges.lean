import CohortCloseEventHistory

namespace Program.CohortCloseEventChanges
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open AccountView (dataPtr)
open FundBuffer (Prefix headerBytes)
open EventBuffer (descriptor)
open ReceiptFinalHistorical (atoms amount)
open ReceiptFinalWords (Pair)
open ReceiptFinalMath (val)
open CollectSequence (bind)
open ReceiptMaterialEventPair (wide)
variable {s t u : SvmState} {r pool p : Ptr} {a b : OrderRule.Row}
open CohortCloseEventInput

open CohortCloseEventHistory (history)
open ReceiptFinalFields (Field piece)

def save (p : Ptr) (cash funds : Pair) : SolanaM Unit := do
  cash.store (p+16) 325
  (cash.add funds).store (p+16) 341
  funds.store (p+16) 357

def changes (r p : Ptr) : SolanaM Unit := do
  let cash ← Pair.load (dataPtr r) 258
  let n ← loadU64 (dataPtr r) 298
  save p cash (Pair.units n)

theorem totals (src : Takeover s r pool a b)
    (h : Prefix 392 s t p (history p a b) 325) :
    ∃ u, changes r p t = .ok () u ∧ Prefix 392 s u p (descriptor p 373 ++ takeover a b) 373 := by
  have data : Field t (dataPtr r) a 354 := ⟨preserve h src.receipt,src.width⟩
  have cash : val (piece t (dataPtr r) 258) = amount a 258 := data.value 258
  have funds : val (Pair.units (t.readU64 (dataPtr r+298))) = gross a := by
    have value : (t.readU64 (dataPtr r+298)).toNat = atoms a 298 :=
      read64 data.im 298 (by have := src.width;omega)
    rw [ReceiptFinalMath.units,value]
    rfl
  have total : val ((piece t (dataPtr r) 258).add (Pair.units (t.readU64 (dataPtr r+298)))) =
      (amount a 258 + gross a) % 2^128 := by rw [ReceiptFinalMath.sum,cash,funds]
  obtain ⟨_,_,o1,o2,c⟩ := wide h _ cash
  obtain ⟨_,_,o3,o4,d⟩ := wide c _ total
  obtain ⟨_,u,o5,o6,z⟩ := wide d _ funds
  refine ⟨u,?_,?_⟩
  · rw [changes,ReceiptFinalFields.read,bind (RouteRule.wordLoad ..)]
    simp only [save,Pair.store,GovernRole.assoc]
    refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o5,?_⟩
    exact o6
  · simp only [takeover,history,CohortCloseEventHistory.initial,headerBytes,List.append_assoc] at z ⊢
    exact z

end Program.CohortCloseEventChanges
