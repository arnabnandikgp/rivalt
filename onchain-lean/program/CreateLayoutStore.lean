import CreateMarginStore
import RegisterProof

namespace Program.CreateLayoutStore
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage CreateMarginStore

/-! Check the three layout fields at their actual unsigned widths.
An accepted entry copies 36 market bytes and all 18 instruction bytes. -/

abbrev limits (tick : UInt64) (shards : UInt16) (cap : UInt64) :=
  0 < tick.toNat ∧ tick.toNat ≤ 1000000000000000 ∧
    [1,2,4,8,16,32].contains shards.toNat ∧ 0 < cap.toNat

def guard (tick : UInt64) (shards : UInt16) (cap : UInt64) :=
  tick > 0 && tick <= 1000000000000000 && shards > 0 &&
    shards <= 32 && (shards &&& (shards-1)) == 0 && cap > 0

theorem allowed (tick : UInt64) (shards : UInt16) (cap : UInt64) :
    guard tick shards cap = true ↔ limits tick shards cap := by
  rw [limits,← RegisterProof.shardCapacity]
  simp only [guard,Bool.and_eq_true,decide_eq_true_eq,and_assoc]
  rfl

def terms (tick : UInt64) (shards : UInt16) (cap : UInt64) : Bytes :=
  encode 8 tick.toNat ++ encode 2 shards.toNat ++ encode 8 cap.toNat

theorem size (tick : UInt64) (shards : UInt16) (cap : UInt64) :
    (terms tick shards cap).length = 18 := by simp [terms,width]

def valid (msg : Ptr) : SolanaM Unit := do
  let tick ← loadU64 msg 8
  let shards ← loadU16 msg 16
  let cap ← loadU64 msg 18
  SolanaM.require (guard tick shards cap) 6021

theorem step {s : SvmState} {msg : Ptr} {tick cap : UInt64} {shards : UInt16}
    (h : BytesAt s (msg+8) (terms tick shards cap)) :
    valid msg s = if limits tick shards cap then .ok () s else .err 6021 s := by
  have first := OwnerImage.read64 h 0 (by rw [size];decide)
  have second := OwnerRead.read16 h 8 (by rw [size];decide)
  have third := OwnerImage.read64 h 10 (by rw [size];decide)
  have one : Wire.read (terms tick shards cap) 0 8 = tick.toNat := by
    have eq : ((terms tick shards cap).drop 0).take 8 = encode 8 tick.toNat := rfl
    rw [Wire.read,eq,roundTrip _ _ tick.toNat_lt]
  have two : Wire.read (terms tick shards cap) 8 2 = shards.toNat := by
    have eq : ((terms tick shards cap).drop 8).take 2 = encode 2 shards.toNat := rfl
    rw [Wire.read,eq,roundTrip _ _ shards.toNat_lt]
  have three : Wire.read (terms tick shards cap) 10 8 = cap.toNat := by
    have eq : ((terms tick shards cap).drop 10).take 8 = encode 8 cap.toNat := rfl
    rw [Wire.read,eq,roundTrip _ _ cap.toNat_lt]
  rw [one,show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at first
  rw [two,UInt64.add_assoc,show (8:Ptr)+UInt64.ofNat 8 = 16 by rfl] at second
  rw [three,UInt64.add_assoc,show (8:Ptr)+UInt64.ofNat 10 = 18 by rfl] at third
  simp only [valid,loadU64,loadU16,rawLoadU64,rawLoadU16,Bind.bind,SolanaM.bind,
    UInt64.toNat_inj.mp first,UInt16.toNat_inj.mp second,UInt64.toNat_inj.mp third,
    SolanaM.require,allowed]
  split <;> rfl

abbrev layoutTag : Ptr := 0xd6f0d82b7c842afb
def record (payload args : Bytes) (b : UInt8) :=
  [251,42,132,124,43,216,240,214,7,b] ++ (payload ++ args)

def save (d m msg : Ptr) (b : UInt8) : SolanaM Unit := do
  Create.init d layoutTag b
  let p := AccountView.dataPtr d
  memcpy (p+10) m 36
  memcpy (p+46) msg 18

theorem written {s : SvmState} {d m msg : Ptr} {payload args : Bytes}
    (im : BytesAt s (AccountView.dataPtr d) (Creation.zeros 64))
    (market : BytesAt s m payload) (input : BytesAt s msg args)
    (plen : payload.length = 36) (alen : args.length = 18)
    (left : Apart (AccountView.dataPtr d) m 64 36)
    (right : Apart (AccountView.dataPtr d) msg 64 18) (b : UInt8) :
    ∃ post, save d m msg b s = .ok () post ∧
      Updated s post (AccountView.dataPtr d) (record payload args b) := by
  have len : (Creation.zeros 64).length = 64 := List.length_replicate
  have room : 10 ≤ (Creation.zeros 64).length := by rw [len];decide
  have init := start im room layoutTag b
  have step := (CreateStore.init im room layoutTag b).1
  have hdr : (encode 8 layoutTag.toNat ++ [7,b]).length = 10 := by simp [width]
  obtain ⟨first,h⟩ := CreateMarginStore.append init market 10 36 hdr plen (by decide)
    (by rw [len];decide) (by rw [len,plen];exact left)
  obtain ⟨second,k⟩ := CreateMarginStore.append h input 46 18
    (by rw [List.length_append,hdr,plen];rfl) alen (by decide)
    (by rw [len];decide) (by rw [len,alen];exact right)
  have all := k.2
  rw [List.drop_eq_nil_of_le (by rw [len,List.length_append,List.length_append,hdr,plen,alen];decide),
    List.append_nil] at all
  simp only [List.append_assoc] at all
  refine ⟨_,?_,all⟩
  simp only [save,Bind.bind,SolanaM.bind,step,first,second]

end Program.CreateLayoutStore
