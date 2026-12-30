import BankPair
import OwnerPairSpec

namespace Program.BankGrant
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
variable {s t : SvmState} {p q len : Ptr} {a d : SerializedAccSpec} {xs : List SerializedAccSpec}
    {i j : Nat} {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

open BankPair BankWire
variable (h : Invocation s p a d 49 r)
    (tag : (message s p [a,d] 49).take 8 = OwnerGrant.tag)
    (time : s.unixTimestamp.toBitVec.toInt = now.time)
include h tag time

theorem decision :
    GovernProof.Success (Owner.entry p s) ↔
    ∃ res, OwnerContract.Delegated r now (first s p a d) (second s p a d)
      (message s p [a,d] 49) res := by
  obtain ⟨link,apart⟩ := inputs h
  rw [(OwnerPairSpec.delegation link tag apart h.aligned time).1]
  exact exists_congr (fun z => (OwnerContract.dispatch_iff ..).symm.trans
    (OwnerContract.delegate_iff _ _ _ _ _ z tag link.length))

theorem committed (op : Owner.entry p s = .ok () t) :
    let owner := first s p a d
    let margin := second s p a d
    let ix := message s p [a,d] 49
    a.isSigner ≠ 0 ∧ d.isWritable ≠ 0 ∧
    ∃ out, OwnerContract.Active r owner margin ∧ Venue.Owner.delegate margin ix now.time = some out ∧
      OwnerOutput.Effects s t (OwnerEntry.parent p [a,d]) out ∧
      OwnerBook.Preserved [owner,margin] [owner,out] ∧ OwnerEvents.traceOf t = OwnerEvents.traceOf s := by
  obtain ⟨link,apart⟩ := inputs h
  obtain ⟨out,rule,effect,book⟩ := (OwnerPairSpec.delegation link tag apart h.aligned time).2 t op
  have host := (OwnerContract.dispatch_iff ..).mpr rule
  obtain ⟨active,valid,k,inc,eq⟩ := (OwnerContract.delegate_iff _ _ _ _ _ _ tag link.length).mp host
  have full := OwnerGrant.agrees link (OwnerPairSpec.initialized link op) tag apart h.aligned time
  rw [op] at full
  have sig := BankPair.flags.mp active.1
  have writable := BankPair.writable.mp active.2.1
  refine ⟨sig,writable,out,active,Venue.Owner.delegate_iff.mpr ⟨valid,k,inc,?_⟩,effect,book,full.1⟩
  exact (List.cons.inj (List.cons.inj (Prod.mk.inj eq).1).2).1

theorem framework (no : ¬ OwnerPair.Initialized r (first s p a d) (second s p a d)) :
    ¬ GovernProof.Success (Owner.entry p s) ∧
    Membership.dispatch r now (message s p [a,d] 49) [first s p a d,second s p a d] = none ∧
    OwnerReceipt.visible s (Owner.entry p s) = s := by
  obtain ⟨link,apart⟩ := inputs h
  have failed : ¬ GovernProof.Success (Owner.entry p s) := fun ⟨_,op⟩ =>
    no (OwnerPairSpec.initialized link op)
  have denied := mt (decision h tag time).mpr failed
  refine ⟨failed,?_,?_⟩
  · cases host : Membership.dispatch r now (message s p [a,d] 49) [first s p a d,second s p a d] with
    | none => rfl
    | some z => exact False.elim (denied ⟨z,(OwnerContract.delegate_iff _ _ _ _ _ _ tag link.length).mp host⟩)
  · cases op : Owner.entry p s with
    | err => rfl
    | ok => exact False.elim (failed ⟨_,op⟩)

end Program.BankGrant
