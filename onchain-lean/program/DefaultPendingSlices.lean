import DefaultPendingUpdate
import FundBuffer

namespace Program.DefaultPendingSlices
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

theorem slice {xs ys : Bytes} (a z : Bytes) {i n : Nat}
    (len : a.length = i) (width : ys.length = n) (split : xs = a ++ ys ++ z) :
    (xs.drop i).take n = ys := by
  rw [split,List.append_assoc,List.drop_left' len,List.take_left' width]

theorem scope (slot : UInt64) (k : UInt8) (w : Width b) :
    ((evidence slot b k).drop 10).take 36 = address b.d ++ mid b := by
  have := w.m
  have := w.ip
  have := w.r
  have := w.risk
  refine slice (encode 8 0x1a9593cbca88e89e ++ [7,k]) (incident b.risk.raw ++ address b.ip ++ field b.ip.raw 129 8 ++ field b.r.raw 108 8 ++ field b.risk.raw 111 8 ++
    field b.risk.raw 197 8 ++ encode 8 slot.toNat ++ mark b.risk.raw ++
    field b.risk.raw 181 16 ++ field b.ip.raw 57 8 ++ field b.ip.raw 45 8 ++ amount b) ?_ ?_ ?_
  all_goals simp [address,asBytes,width,mid,field,incident,amount,mark,evidence,List.append_assoc] <;> omega

theorem incidentPart (slot : UInt64) (k : UInt8) (w : Width b) :
    ((evidence slot b k).drop 46).take 16 = incident b.risk.raw := by
  have := w.m
  have := w.ip
  have := w.r
  have := w.risk
  refine slice (encode 8 0x1a9593cbca88e89e ++ [7,k] ++ address b.d ++ mid b) (address b.ip ++ field b.ip.raw 129 8 ++ field b.r.raw 108 8 ++ field b.risk.raw 111 8 ++
    field b.risk.raw 197 8 ++ encode 8 slot.toNat ++ mark b.risk.raw ++
    field b.risk.raw 181 16 ++ field b.ip.raw 57 8 ++ field b.ip.raw 45 8 ++ amount b) ?_ ?_ ?_
  all_goals simp [address,asBytes,width,mid,field,incident,amount,mark,evidence,List.append_assoc] <;> omega

theorem account (slot : UInt64) (k : UInt8) (w : Width b) :
    ((evidence slot b k).drop 62).take 32 = address b.ip := by
  have := w.m
  have := w.ip
  have := w.r
  have := w.risk
  refine slice (encode 8 0x1a9593cbca88e89e ++ [7,k] ++ address b.d ++ mid b ++ incident b.risk.raw) (field b.ip.raw 129 8 ++ field b.r.raw 108 8 ++ field b.risk.raw 111 8 ++
    field b.risk.raw 197 8 ++ encode 8 slot.toNat ++ mark b.risk.raw ++
    field b.risk.raw 181 16 ++ field b.ip.raw 57 8 ++ field b.ip.raw 45 8 ++ amount b) ?_ ?_ ?_
  all_goals simp [address,asBytes,width,mid,field,incident,amount,mark,evidence,List.append_assoc] <;> omega

theorem loss (slot : UInt64) (k : UInt8) (w : Width b) :
    ((evidence slot b k).drop 182).take 16 = amount b := by
  have := w.m
  have := w.ip
  have := w.r
  have := w.risk
  refine slice (encode 8 0x1a9593cbca88e89e ++ [7,k] ++ address b.d ++ mid b ++ incident b.risk.raw ++ address b.ip ++ field b.ip.raw 129 8 ++ field b.r.raw 108 8 ++ field b.risk.raw 111 8 ++
    field b.risk.raw 197 8 ++ encode 8 slot.toNat ++ mark b.risk.raw ++
    field b.risk.raw 181 16 ++ field b.ip.raw 57 8 ++ field b.ip.raw 45 8) ([]) ?_ ?_ ?_
  all_goals simp [address,asBytes,width,mid,field,incident,amount,mark,evidence,List.append_assoc] <;> omega

theorem sequencePart {a : Raw} (w : 243 ≤ a.data.length) :
    ((updated a).drop 230).take 8 = sequence a := by
  refine slice (a.data.take 213 ++ [1] ++ encode 8 (advance a 214) ++ encode 8 (advance a 222))
    (field a 238 4 ++ [1] ++ a.data.drop 243) ?_ (width ..) ?_
  · simp [width];omega
  · simp only [updated,List.append_assoc]

end Program.DefaultPendingSlices
