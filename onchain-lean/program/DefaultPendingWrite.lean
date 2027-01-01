import DefaultPendingFirst

namespace Program.DefaultPendingWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultPendingRule
open DefaultPendingWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open DefaultPendingFields (Data Width)
open DefaultPendingPlan (admitCase)
open FundChunk (Chunk)
open CollectSequence (bind)
variable {slot : UInt64} {k : UInt8} {d : Ptr}
open AdlPermitTerminal (left)
open DefaultPendingSpace (Layout)
open DefaultPendingFirst (preamble)

structure Extra (s : SvmState) (d : Ptr) (b : Bundle) (slot : UInt64) : Prop where
  observed : BytesAt s (d-40) (encode 8 slot.toNat)
  debt : BytesAt s d (amount b)
  price : BytesAt s (d+16) (mark b.risk.raw)

theorem write (im : Data s q b) (w : Width b) (lay : Layout q b)
    (ix : BytesAt s q.ix msg) (len : 16 ≤ msg.length)
    (ok : preview msg b.risk.raw) (k : UInt8)
    (scratch : Extra s d b slot) (low : 40 ≤ d.toNat) (sep : d.toNat+32 ≤ (dataPtr q.dst).toNat) :
    ∃ t, DefaultPending.write q.d q.m (dataPtr q.risk) q.ip (dataPtr q.r) q.dst q.ix d (d-40) k s = .ok () t ∧
      Chunk s t (dataPtr q.dst) 198 (evidence slot b k) := by
  have last := lay.last
  have := q.ix.toNat_lt
  have owner := lay.owner
  have dst := lay.target
  have key := lay.key
  have lo := lay.riskBeforeKey
  have ip := lay.ip.right
  have recEnd := lay.r.right
  have sw := w.ip
  have rw := w.risk
  have ew := w.r
  have clk : (d-40).toNat+40 = d.toNat := by
    rw [UInt64.toNat_sub_of_le]
    · rw [show (40:Ptr).toNat = 40 by rfl];omega
    · exact UInt64.le_iff_toNat_le.mpr (by change 40 ≤ d.toNat;omega)
  have markPos : (d+16).toNat = d.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  obtain ⟨hslot,hdebt,hmark⟩ := scratch
  obtain ⟨v0,o0,c0⟩ := DefaultPendingFirst.first im w lay ix len ok k
  obtain ⟨v1,o1,c1⟩ := left c0 im.ip.bytes (by omega) (by omega) 129 8 (by omega)
  obtain ⟨v2,o2,c2⟩ := left c1 im.r.bytes (by omega) (by omega) 108 8 (by omega)
  obtain ⟨v3,o3,c3⟩ := left c2 im.risk.bytes (by omega) (by omega) 111 8 (by omega)
  obtain ⟨v4,o4,c4⟩ := left c3 im.risk.bytes (by omega) (by omega) 197 8 (by omega)
  obtain ⟨v5,o5,c5⟩ := MakerInitSpan.append c4 hslot 8 (width ..) (by decide)
    (by omega) (.inr (by omega))
  obtain ⟨v6,o6,c6⟩ := MakerInitSpan.append c5 hmark 16 (width ..) (by decide)
    (by omega) (.inr (by omega))
  obtain ⟨v7,o7,c7⟩ := left c6 im.risk.bytes (by omega) (by omega) 181 16 (by omega)
  obtain ⟨v8,o8,c8⟩ := left c7 im.ip.bytes (by omega) (by omega) 57 8 (by omega)
  obtain ⟨v9,o9,c9⟩ := left c8 im.ip.bytes (by omega) (by omega) 45 8 (by omega)
  obtain ⟨v10,o10,c10⟩ := MakerInitSpan.append c9 hdebt 16 (width ..) (by decide)
    (by omega) (.inr (by omega))
  refine ⟨v10,?_,c10⟩
  rw [DefaultPending.write,bind o0,DefaultPending.lastCase]
  refine (bind_ok_iff ..).mpr ⟨(),v1,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),v2,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),v3,o3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),v4,o4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),v5,o5,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),v6,o6,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),v7,o7,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),v8,o8,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),v9,o9,?_⟩
  exact o10

end Program.DefaultPendingWrite
