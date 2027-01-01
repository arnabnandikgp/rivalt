import MarketReserves
import MarketReservesRule
import StartWrite

namespace Program.MarketReservesWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesRule (Bundle Bumps insurance fees settlement mid)
open AccountView (dataPtr keyPtr)
open Governance (asBytes)
open FundChunk (Chunk)
variable {s t : SvmState} {p m d v y : Ptr} {i n : Nat} {bs : Bytes}

theorem sequence (zero : BytesAt s p (List.replicate (i+n+8) 0))
    (hdr : Chunk s t p i bs) (positive : 0 < n) :
    Chunk s (t.writeU64 (p+UInt64.ofNat (i+n)) 1) p (i+n+8)
      (bs ++ Creation.zeros n ++ encode 8 1) := by
  have low := zero.fits
  rw [List.length_replicate] at low
  have pre : BytesAt s p (List.replicate (i+n) 0) := by
    have a := FundChunk.part zero 0 (i+n) (by simp) (by omega)
    simpa [List.take_replicate,Nat.min_eq_left] using a
  have fill := StartWrite.vacant pre hdr positive
  exact fill.join (FundChunk.word t _ 1 (by rw [u64_add_ofNat_toNat_noWrap (by omega)];omega))
    rfl (by omega)

theorem fee (b : Bundle) (k : Bumps) (key : BytesAt s (keyPtr m) (asBytes b.market.raw.account.key))
    (before : (keyPtr m).toNat+32 ≤ (dataPtr y).toNat)
    (fresh : BytesAt s (dataPtr y) (Creation.zeros 69)) :
    ∃ t, MarketReserves.feesWrite y m k.fees s = .ok () t ∧
      Chunk s t (dataPtr y) 69 (fees b k) := by
  have room := fresh.fits
  rw [Creation.zeros,List.length_replicate] at room
  have h := StartWrite.beginRecord s (dataPtr y) 0xdbdd449ca22fbbe7 k.fees (by omega)
  obtain ⟨u,copy,c⟩ := MakerInitSpan.append h key 32 (width ..) (by decide) (by omega) (.inr before)
  refine ⟨_,?_,sequence (n := 19) fresh c (by decide)⟩
  simp only [MarketReserves.feesWrite,Create.init,Bind.bind,SolanaM.bind,storeU64,rawStoreU64,
    storeU8,rawStoreU8,UInt64.add_zero]
  rw [show UInt64.ofNat 10 = 10 by rfl,show UInt64.ofNat 32 = 32 by rfl] at copy
  rw [copy];rfl

theorem ins (b : Bundle) (k : Bumps)
    (market : BytesAt s (keyPtr m) (asBytes b.market.raw.account.key))
    (vault : BytesAt s (keyPtr v) (asBytes b.vault.raw.account.key))
    (left : (keyPtr m).toNat+32 ≤ (dataPtr y).toNat)
    (right : (keyPtr v).toNat+32 ≤ (dataPtr y).toNat)
    (fresh : BytesAt s (dataPtr y) (Creation.zeros 92)) :
    ∃ t, MarketReserves.insurance y m v k.ins k.vault k.auth s = .ok () t ∧
      Chunk s t (dataPtr y) 92 (insurance b k) := by
  have room := fresh.fits
  rw [Creation.zeros,List.length_replicate] at room
  have h := StartWrite.beginRecord s (dataPtr y) 0xe1970b03a7939a88 k.ins (by omega)
  obtain ⟨u,first,c⟩ := MakerInitSpan.append h market 32 (width ..) (by decide) (by omega) (.inr left)
  obtain ⟨w,second,c'⟩ := MakerInitSpan.append c vault 32 (width ..) (by decide) (by omega) (.inr right)
  have one := c'.join (FundChunk.byte _ (dataPtr y+74) k.vault) rfl (by omega)
  have two := one.join (FundChunk.byte _ (dataPtr y+75) k.auth) rfl (by omega)
  rw [List.append_assoc _ [k.vault] [k.auth]] at two
  refine ⟨_,?_,sequence (n := 8) fresh two (by decide)⟩
  simp only [MarketReserves.insurance,Create.init,Bind.bind,SolanaM.bind,storeU64,rawStoreU64,
    storeU8,rawStoreU8,UInt64.add_zero]
  rw [show UInt64.ofNat 10 = 10 by rfl,show UInt64.ofNat 32 = 32 by rfl] at first
  rw [show UInt64.ofNat (10+32) = 42 by rfl,show UInt64.ofNat 32 = 32 by rfl] at second
  simp only [first,second];rfl

theorem pool (b : Bundle) (k : Bumps)
    (dom : BytesAt s (keyPtr d) (asBytes b.domain.raw.account.key))
    (market : BytesAt s (dataPtr m+42) (mid b))
    (size : (mid b).length = 4)
    (left : (keyPtr d).toNat+32 ≤ (dataPtr y).toNat)
    (right : (dataPtr m+42).toNat+4 ≤ (dataPtr y).toNat)
    (fresh : BytesAt s (dataPtr y) (Creation.zeros 88)) :
    ∃ t, MarketReserves.settlement y d m k.pool s = .ok () t ∧
      Chunk s t (dataPtr y) 88 (settlement b k) := by
  have room := fresh.fits
  rw [Creation.zeros,List.length_replicate] at room
  have h := StartWrite.beginRecord s (dataPtr y) 0x51b763cb3a2c481a k.pool (by omega)
  obtain ⟨u,first,c⟩ := MakerInitSpan.append h dom 32 (width ..) (by decide) (by omega) (.inr left)
  obtain ⟨w,second,c'⟩ := MakerInitSpan.append c market 4 size (by decide) (by omega) (.inr right)
  refine ⟨w,?_,StartWrite.vacant (n := 42) fresh c' (by decide)⟩
  simp only [MarketReserves.settlement,Create.init,Bind.bind,SolanaM.bind,storeU64,rawStoreU64,
    storeU8,rawStoreU8,UInt64.add_zero]
  rw [show UInt64.ofNat 10 = 10 by rfl,show UInt64.ofNat 32 = 32 by rfl] at first
  rw [first];exact second

end Program.MarketReservesWrite
