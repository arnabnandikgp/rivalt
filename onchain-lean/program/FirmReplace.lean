import FirmDecode
import MakerInitRule

namespace Program.FirmReplace
open Venue Wire
open CashAccounts CashWire FirmDecode FirmRule
open FirmInterval (Safe)
open MakerInitRule (part)

def payload (before t : Bytes) :=
  t.take (size t) ++ List.replicate (size before - size t) 0 ++
    before.drop (max (size before) (size t))

def image (e : Env) (book : Raw) (x : Bytes) (depth : UInt64) (lo hi : Nat) :=
  let next := book.data.take 74 ++ x.take 32 ++ encode 8 ((word book 106).toNat+1) ++
    encode 8 ((word book 114).toNat+1) ++ encode 8 depth.toNat ++
    part x 32 8 ++ encode 8 lo ++ encode 8 hi ++ encode 8 e.slot.toNat ++
    encode 8 e.time.toNat ++ part x 40 16 ++ [1] ++ payload (book.data.drop 187) (x.drop 56)
  {book with data := next}

def allowed (e : Env) (book : Raw) (x : Bytes) (expected : UInt64) (lo hi : Nat) :=
  word book 114 == expected && lo ≤ (value x 32).toNat && (value x 32).toNat ≤ hi &&
    e.slot < value x 40 && e.time.toBitVec.toInt < (value x 48).toBitVec.toInt &&
    room book false && size (book.data.drop 187) ≤ 1563

def replace (e : Env) (book : Raw) (x : Bytes) (expected depth : UInt64) : Option Raw := do
  guard (56 ≤ x.length)
  let (lo,hi) ← readBounds (x.drop 56)
  guard (allowed e book x expected lo hi)
  return image e book x depth lo hi

variable {e : Env} {book out : Raw} {x : Bytes} {expected depth : UInt64}

theorem decision : replace e book x expected depth = some out ↔
    56 ≤ x.length ∧ ∃ lo hi, readBounds (x.drop 56) = some (lo,hi) ∧
      allowed e book x expected lo hi ∧ image e book x depth lo hi = out := by
  simp [replace,guard,Option.bind_eq_some_iff]

theorem safe (ok : replace e book x expected depth = some out) :
    Safe (unpack (x.drop 56)) (value x 32).toNat := by
  obtain ⟨_,lo,hi,pass,ok,_⟩ := decision.mp ok
  apply (FirmInterval.tight (fit pass).2.2.2 _).mp
  simp only [allowed,Bool.and_eq_true,decide_eq_true_eq] at ok
  exact ⟨ok.1.1.1.1.1.2,ok.1.1.1.1.2⟩

theorem sizePayload {before t : Bytes} (old : size before ≤ before.length)
    (space : size t ≤ before.length) (fits : size t ≤ t.length) :
    (payload before t).length = before.length ∧
    (payload before t).take (size t) = t.take (size t) ∧
    (payload before t).drop (size t) = List.replicate (size before - size t) 0 ++
      before.drop (max (size before) (size t)) := by
  have n : (t.take (size t)).length = size t := by simp [List.length_take,Nat.min_eq_left fits]
  simp only [payload,List.append_assoc]
  generalize ht : t.take (size t) = head at *
  rw [← n]
  simp only [List.length_append,List.length_drop,List.length_replicate,List.take_left,List.drop_left]
  exact ⟨by omega,trivial,trivial⟩

end Program.FirmReplace
