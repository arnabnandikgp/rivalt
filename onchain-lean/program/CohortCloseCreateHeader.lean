import CohortCloseCreatePaid

namespace Program.CohortCloseCreateHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CohortCloseCreateRule
open MarketReservesRule (vacant)
open MarketReservesFrame (Record Window)
open AccountView (dataPtr)
open MarketReservesAccount (credit)
open FundChunk (Chunk)
variable {s t u v w : SvmState} {rt : StartRule.Runtime}
variable {q : Slots} {b : Roles} {rb gb : UInt8}

structure Empty (s : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Roles) : Prop where
  receipt : Record s q.receipt rt.env.program 370 (credit rt b.receipt 370) (Creation.zeros 370)
  progress : Record s q.progress rt.env.program 103 (credit rt b.progress 103) (Creation.zeros 103)

theorem allocated (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (lay : Layout q)
    (paid : Paid s u v q rt b) : Empty v q rt b := by
  have before := lay.first
  have next := lay.second
  have own := lay.progress.owner
  have coin := lay.payer
  have above := lay.receipt.low
  have cap := lay.receipt.pad
  have le := paid.first.2.stack
  have w : Window u v (q.receipt.toNat+40) (q.receipt.toNat+88+370) :=
    Window.call paid.second.2 (by omega) (by omega) (by omega)
  have r : Record u q.receipt rt.env.program 370 (credit rt b.receipt 370) (Creation.zeros 370) :=
    Record.allocated paid.first.1
  exact ⟨r.shift lay.receipt w (by omega) (by omega) (by omega),Record.allocated paid.second.1⟩

structure Saved (s t : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Roles)
    (rb gb : UInt8) : Prop where
  receipt : Record t q.receipt rt.env.program 370 (credit rt b.receipt 370) (receiptHeader rb)
  progress : Record t q.progress rt.env.program 103 (credit rt b.progress 103) (progressHeader gb)
  writes : ∃ v, Chunk s v (dataPtr q.receipt) 370 (receiptHeader rb) ∧
    Chunk v t (dataPtr q.progress) 103 (progressHeader gb)
  rent : t.rent = s.rent

theorem written (a : Empty s q rt b) (lay : Layout q) (rb gb : UInt8) :
    ∃ t, CohortCloseCreate.headers q.receipt q.progress rb gb s = .ok () t ∧
      Saved s t q rt b rb gb := by
  have first := lay.receipt.data
  have last := lay.progress.data
  have next := lay.second
  have endAt := lay.progress.pad
  have hdr := StartWrite.beginRecord s (dataPtr q.receipt) 0xce0df12a564da44a rb (by omega)
  have c1 := StartWrite.vacant (i:=10) (n:=360) a.receipt.payload hdr (by decide)
  let v := ((s.writeU64 (dataPtr q.receipt) 0xce0df12a564da44a).writeU8
    (dataPtr q.receipt+8) 7).writeU8 (dataPtr q.receipt+9) rb
  have w : Window s v (q.progress.toNat+40) (2^64) := Window.chunk c1 (.inr (by omega))
  have later := a.progress.shift lay.progress w (by omega) (by omega) (by omega)
  have tail := StartWrite.beginRecord v (dataPtr q.progress) 0x261d9ad26fda9fd7 gb (by omega)
  have c2 := StartWrite.vacant (i:=10) (n:=93) later.payload tail (by decide)
  have z : Window _ _ 0 (dataPtr q.progress).toNat := Window.chunk c2 (.inl (by omega))
  have retain := (a.receipt.write lay.receipt c1).shift lay.receipt z
    (by omega) (by omega) (by omega)
  refine ⟨_,?_,retain,later.write lay.progress c2,⟨_,c1,c2⟩,rfl⟩
  simp only [CohortCloseCreate.headers,Create.init,Bind.bind,SolanaM.bind,storeU64,rawStoreU64,
    storeU8,rawStoreU8,UInt64.add_zero]
  rfl

end Program.CohortCloseCreateHeader
