import TradeDecision

namespace Program.TradeAdmission
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open RouteAccepted (Images)
open PlaceBinding (Route generation)
open PlaceVector (Ready)
variable {s t : SvmState} {p a b x m r d u slot now : Ptr} {msg : Bytes}
    {signing market ma record risk st : Raw} {actor : Key} {packed : Bool}

theorem rates (ok : TradeDecision.Valid st risk slot.toNat now.toBitVec.toInt)
    (bank : Raw) (i : Nat) : CollectRow.Rates (CollectRates.row bank risk i) := by
  exact (CollectRates.valid bank risk i).mp ok.2.2.2.2.2.2.2.2.2

/-- The same risk image and both clocks drive the snapshot and order.
The snapshot stage precedes the supplied position reader. -/
theorem selected {lookup : SolanaM Ptr} {Spec : Ptr → Prop}
    (im : BytesAt s p msg) (fmt : PlaceShape.Format msg packed)
    (h : Images s a b x m r d signing market ma record risk actor)
    (len : ma.data.length = 1698)
    (si : BytesAt s u st.data) (sl : st.data.length = 51) (rl : risk.data.length = 243)
    (derive : ∀ gen v, lookup s = .ok gen v ↔ Spec gen ∧ v = s) :
    PlacePosition.check p a b x m r d slot now packed
      (TradeSnapshot.verify u d slot now >>= fun _ => lookup) s = .ok () t ↔
      Ready ma packed ∧ PlaceTerms.Policy msg ∧
      (TradeDecision.Valid st risk slot.toNat now.toBitVec.toInt ∧ Spec (generation msg)) ∧
      Route msg signing market ma record risk actor slot now ∧ t = s := by
  apply PlaceBinding.selected (Spec := fun gen =>
    TradeDecision.Valid st risk slot.toNat now.toBitVec.toInt ∧ Spec gen) im fmt h len
  intro gen v
  simp only [bind_ok_iff,OwnerContext.one,TradeDecision.accepted si sl h.oracle rl]
  constructor
  · rintro ⟨_,⟨good,rfl⟩,ok⟩
    exact and_assoc.mpr ⟨good,(derive gen v).mp ok⟩
  · rintro ⟨⟨good,yes⟩,same⟩
    exact ⟨s,⟨good,rfl⟩,(derive gen v).mpr ⟨yes,same⟩⟩

end Program.TradeAdmission
