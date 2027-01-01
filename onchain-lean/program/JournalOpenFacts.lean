import JournalOpenRent

namespace Program.JournalOpenFacts
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (dataPtr)
open Governance (asBytes)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}
open JournalOpenRule
variable {f : Fixed}
open JournalOpenHeader (Slots slots Images)
variable {q : Slots}

variable {count : Ptr}
open JournalOpenStored (Written)

private theorem cut {pre part tail : Bytes} {off n : Nat}
    (src : BytesAt s p ((pre ++ part) ++ tail))
    (a : pre.length = off) (b : part.length = n) (positive : 0 < n) :
    BytesAt s (p+UInt64.ofNat off) part := by
  have sub := FundChunk.part src off n (by simp [a,b]) positive
  rw [List.append_assoc,←a,List.drop_left,←b,List.take_left] at sub
  rw [a] at sub
  exact sub

structure Empty (s : SvmState) (q : Slots) (msg : Bytes) (f : Fixed) : Prop where
  domain : AccountImage.KeyAt s (dataPtr q.y+10) f.dom.raw.account.key
  market : AccountImage.KeyAt s (dataPtr q.y+42) f.market.raw.account.key
  source : AccountImage.KeyAt s (dataPtr q.y+74) f.insurance.raw.account.key
  shard : BytesAt s (dataPtr q.y+106) [0,0]
  limit : (s.readU64 (dataPtr q.y+108)).toNat = Wire.read msg 8 8
  bound : (s.readU64 (dataPtr q.y+108)).toNat ≤ 1000000000000000
  counters : BytesAt s (dataPtr q.y+116) (List.replicate 88 0)

/-- The eight signed bytes remain the exact budget. Funding epoch,
gross draw, refund units, cumulative draw and refund, written-off units
and sequence all start at zero. -/
theorem empty (write : Written s t q rt msg f bump) (ok : allowed msg) :
    Empty t q msg f := by
  let h : Bytes := [242,27,62,93,203,176,187,148,7,bump]
  let d := asBytes f.dom.raw.account.key
  let m := asBytes f.market.raw.account.key
  let i := asBytes f.insurance.raw.account.key
  let z : Bytes := [0,0]
  let val := (msg.drop 8).take 8
  let tail : Bytes := List.replicate 88 0
  have hl : h.length = 10 := rfl
  have dl : d.length = 32 := width ..
  have ml : m.length = 32 := width ..
  have il : i.length = 32 := width ..
  have zl : z.length = 2 := rfl
  have vl : val.length = 8 := by
    have := ok.1
    simp only [val,List.length_take,List.length_drop]
    omega
  have tl : tail.length = 88 := List.length_replicate
  have im : BytesAt t (dataPtr q.y) (h ++ d ++ m ++ i ++ z ++ val ++ tail) := write.payload
  have size : (h ++ d ++ m ++ i ++ z).length = 108 := by
    simp only [List.length_append,hl,dl,ml,il,zl]
  have sub := cut im size vl (by decide)
  have amount : (t.readU64 (dataPtr q.y+108)).toNat = Wire.read msg 8 8 := by
    have a := read64 sub 0 (by omega)
    rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,Wire.read,List.drop_zero,←vl,
      List.take_length] at a
    exact a
  have blank : BytesAt t (dataPtr q.y+116) tail := by
    rw [←List.append_nil (h ++ d ++ m ++ i ++ z ++ val ++ tail)] at im
    exact cut (off:=116) im (by rw [List.length_append,size,vl]) tl (by decide)
  rw [List.append_assoc] at im
  have shard := cut (off:=106) im (by simp only [List.length_append,hl,dl,ml,il]) zl (by decide)
  rw [List.append_assoc] at im
  have src := cut (off:=74) im (by simp only [List.length_append,hl,dl,ml]) il (by decide)
  rw [List.append_assoc] at im
  have market := cut (off:=42) im (by simp only [List.length_append,hl,dl]) ml (by decide)
  rw [List.append_assoc] at im
  have domain := cut im hl dl (by decide)
  exact ⟨domain.data,market.data,src.data,shard,amount,by rw [amount];exact ok.2,blank⟩

end Program.JournalOpenFacts
