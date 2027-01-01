import PlaceHeader

namespace Program.PlaceBalance
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open FundChunk (Chunk)
variable {s t : SvmState} {p f gen rev qty risk fee : Ptr}

theorem build (s : SvmState) (p gen rev qty risk fee : Ptr) (room : p.toNat+57 ≤ 2^64) :
    ∃ t, PlaceStore.balance p gen rev qty risk fee s = .ok () t ∧
      Chunk s t p 57 (PlaceLayout.balances gen rev qty risk fee) := by
  have a := FundChunk.word s p gen (by omega)
  have first : storeU64 p 0 gen s = .ok () (s.writeU64 p gen) := by
    simp only [storeU64,UInt64.add_zero];rfl
  obtain ⟨_,c1,b⟩ := PlaceHeader.appendWord a rev (by omega)
  obtain ⟨_,c2,c⟩ := PlaceHeader.appendWord b qty (by omega)
  obtain ⟨_,c3,d⟩ := PlaceHeader.appendWord c risk (by omega)
  obtain ⟨_,c4,e⟩ := PlaceHeader.appendWord d qty (by omega)
  obtain ⟨_,c5,f⟩ := PlaceHeader.appendWord e risk (by omega)
  obtain ⟨_,c6,g⟩ := PlaceHeader.appendWord f fee (by omega)
  have endRow := g.join (FundChunk.byte _ (p+56) 1) rfl (by omega)
  refine ⟨_,?_,endRow⟩
  simp only [show UInt64.ofNat 8 = 8 by rfl,show UInt64.ofNat (8+8) = 16 by rfl,
    show UInt64.ofNat (8+8+8) = 24 by rfl,show UInt64.ofNat (8+8+8+8) = 32 by rfl,
    show UInt64.ofNat (8+8+8+8+8) = 40 by rfl,
    show UInt64.ofNat (8+8+8+8+8+8) = 48 by rfl] at c1 c2 c3 c4 c5 c6
  rw [PlaceStore.balance,bind first,bind c1,bind c2,bind c3,bind c4,bind c5,bind c6]
  rfl

end Program.PlaceBalance
