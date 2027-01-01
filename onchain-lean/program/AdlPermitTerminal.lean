import AdlPermitBytes

namespace Program.AdlPermitTerminal
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open AdlPermitRule
open AdlPermitWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open AdlPermitFields (Data Width)
open AdlPermitPlan (admitCase)
open FundChunk (Chunk)
open CollectSequence (bind)
variable {slot : UInt64} {k : UInt8} {d : Ptr}
open AdlPermitBytes (Facts)
variable {i : Nat} {xs : Bytes} {src : Ptr}

theorem left {ys : Bytes} (c : Chunk s t p i xs) (im : BytesAt s src ys)
    (lo : src.toNat+ys.length ≤ p.toNat) (room : p.toNat+208 ≤ 2^64)
    (j n : Nat) (fit : j+n ≤ ys.length)
    (cap : i+n ≤ 208 := by decide) (positive : 0 < n := by decide) :
    ∃ u, memcpy (p+UInt64.ofNat i) (src+UInt64.ofNat j) (UInt64.ofNat n) t = .ok () u ∧
      Chunk s u p (i+n) (xs ++ (ys.drop j).take n) := by
  have off : (src+UInt64.ofNat j).toNat = src.toNat+j := u64_add_ofNat_toNat_noWrap (by omega)
  exact MakerInitSpan.append c (FundChunk.part im j n fit positive) n (by simp;omega) positive (by omega)
    (.inr (by omega))

theorem right {ys : Bytes} (c : Chunk s t p i xs) (im : BytesAt s src ys)
    (high : p.toNat+208 ≤ src.toNat) (j n : Nat) (fit : j+n ≤ ys.length)
    (cap : i+n ≤ 208 := by decide) (positive : 0 < n := by decide) :
    ∃ u, memcpy (p+UInt64.ofNat i) (src+UInt64.ofNat j) (UInt64.ofNat n) t = .ok () u ∧
      Chunk s u p (i+n) (xs ++ (ys.drop j).take n) := by
  have endAt := im.fits
  have off : (src+UInt64.ofNat j).toNat = src.toNat+j := u64_add_ofNat_toNat_noWrap (by omega)
  exact MakerInitSpan.append c (FundChunk.part im j n fit positive) n (by simp;omega) positive (by omega)
    (.inl (by omega))

structure Read (s : SvmState) (q : Slots) (b : Bundle) (msg : Bytes) : Prop where
  caseData : BytesAt s (dataPtr q.e) b.e.raw.data
  ix : BytesAt s q.ix msg
  caseEnd : (dataPtr q.e).toNat+b.e.raw.data.length ≤ (dataPtr q.dst).toNat
  high : (dataPtr q.dst).toNat+208 ≤ q.ix.toNat

def tail (xs msg : Bytes) (b : Bundle) :=
  xs ++ (msg.drop 16).take 32 ++ (msg.drop 8).take 8 ++ (msg.drop 48).take 8 ++
    field b.ip.raw 129 8 ++ field b.risk.raw 214 8 ++ [0]

theorem finish (f : Facts b msg) (im : Read s q b msg)
    (c : Chunk s t (dataPtr q.dst) i xs) (fit : i+65 ≤ 208) :
    ∃ u, AdlPermit.endFields (dataPtr q.dst+UInt64.ofNat i) q.ix (dataPtr q.e) t = .ok () u ∧
      Chunk s u (dataPtr q.dst) (i+65) (tail xs msg b) := by
  have hi := im.high
  have := q.ix.toNat_lt
  have len := f.len
  have w := f.wide
  obtain ⟨a,first,c1⟩ := right c im.ix hi 16 32 (by omega) (by omega)
  obtain ⟨z,second,c2⟩ := right c1 im.ix hi 8 8 (by omega) (by omega)
  obtain ⟨y,third,c3⟩ := right c2 im.ix hi 48 8 (by omega) (by omega)
  obtain ⟨j,fourth,c4⟩ := left c3 im.caseData im.caseEnd (by omega) 94 8 (by omega) (by omega)
  obtain ⟨k,fifth,c5⟩ := left c4 im.caseData im.caseEnd (by omega) 54 8 (by omega) (by omega)
  have c6 := c5.join (FundChunk.byte k (dataPtr q.dst+UInt64.ofNat i+64) 0)
    (by rw [UInt64.add_assoc];simp only [UInt64.ofNat_add,UInt64.add_assoc];rfl) (by omega)
  have addr (j : Nat) : dataPtr q.dst+UInt64.ofNat i+UInt64.ofNat j =
      dataPtr q.dst+UInt64.ofNat (i+j) := by rw [UInt64.add_assoc,UInt64.ofNat_add]
  refine ⟨k.writeU8 (dataPtr q.dst+UInt64.ofNat i+64) 0,?_,?_⟩
  · rw [AdlPermit.endFields]
    refine (bind_ok_iff ..).mpr ⟨(),a,first,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),z,?_,?_⟩
    · rw [show dataPtr q.dst+UInt64.ofNat i+32 = _ from addr 32];exact second
    refine (bind_ok_iff ..).mpr ⟨(),y,?_,?_⟩
    · rw [show dataPtr q.dst+UInt64.ofNat i+40 = _ from addr 40];exact third
    refine (bind_ok_iff ..).mpr ⟨(),j,?_,?_⟩
    · rw [show dataPtr q.dst+UInt64.ofNat i+48 = _ from addr 48];exact fourth
    refine (bind_ok_iff ..).mpr ⟨(),k,?_,?_⟩
    · rw [show dataPtr q.dst+UInt64.ofNat i+56 = _ from addr 56];exact fifth
    rfl
  · rw [tail,← f.generation,← f.policy]
    exact c6

end Program.AdlPermitTerminal
