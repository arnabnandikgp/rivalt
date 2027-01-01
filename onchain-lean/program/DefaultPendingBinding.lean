import DefaultPendingRent

namespace Program.DefaultPendingBinding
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

theorem extract {data x y : Bytes} {i n : Nat}
    (before : data.drop i = x ++ y) (size : x.length = n) :
    (data.drop i).take n = x ∧ data.drop (i+n) = y :=
  ⟨by rw [before,List.take_left' size],by rw [←List.drop_drop,before,List.drop_left' size]⟩

structure Bound (a : Raw) (slot : UInt64) (b : Bundle) (k : UInt8) : Prop where
  header : field a 0 10 = encode 8 0x1a9593cbca88e89e ++ [7,k]
  domain : field a 10 32 = address b.d
  market : field a 42 4 = mid b
  epoch : field a 46 8 = encode 8 (advance b.risk.raw 222)
  revision : field a 54 8 = encode 8 (advance b.risk.raw 214)
  position : field a 62 32 = address b.ip
  generation : field a 94 8 = field b.ip.raw 129 8
  record : field a 102 8 = field b.r.raw 108 8
  source : field a 110 8 = field b.risk.raw 111 8
  fundingEpoch : field a 118 8 = field b.risk.raw 197 8
  observed : field a 126 8 = encode 8 slot.toNat
  price : field a 134 16 = mark b.risk.raw
  fundingIndex : field a 150 16 = field b.risk.raw 181 16
  quantity : field a 166 8 = field b.ip.raw 57 8
  cash : field a 174 8 = field b.ip.raw 45 8
  deficit : field a 182 16 = amount b

theorem bound (h : admitCase rt slot msg b rest k) :
    Bound (output rt slot b k).dst.raw slot b k := by
  let a := (output rt slot b k).dst.raw
  have widths := DefaultPendingFields.width h.2.2.1
  have := widths.m
  have := widths.ip
  have := widths.risk
  have := widths.r
  have eq : a.data.drop 0 = evidence slot b k := rfl
  unfold evidence incident at eq
  simp only [List.append_assoc] at eq
  obtain ⟨header,step⟩ := extract eq (width ..)
  obtain ⟨schema,step⟩ := extract step (show [7,k].length = 2 by rfl)
  have head : field a 0 10 = encode 8 0x1a9593cbca88e89e ++ [7,k] := by
    rw [field,AdlPermitBytes.split _ 0 8 2,header,schema]
  obtain ⟨domain,step⟩ := extract step (show (address b.d).length = 32 by exact width ..)
  obtain ⟨id,step⟩ := extract step (show (mid b).length = 4 by simp [mid,field];omega)
  obtain ⟨epoch,step⟩ := extract step (width ..)
  obtain ⟨revision,step⟩ := extract step (width ..)
  obtain ⟨ip,step⟩ := extract step (show (address b.ip).length = 32 by exact width ..)
  obtain ⟨gen,step⟩ := extract step (show (field b.ip.raw 129 8).length = 8 by simp [field];omega)
  obtain ⟨recSeq,step⟩ := extract step (show (field b.r.raw 108 8).length = 8 by simp [field];omega)
  obtain ⟨sourceSeq,step⟩ := extract step (show (field b.risk.raw 111 8).length = 8 by simp [field];omega)
  obtain ⟨fundingEpoch,step⟩ := extract step (show (field b.risk.raw 197 8).length = 8 by simp [field];omega)
  obtain ⟨observed,step⟩ := extract step (width ..)
  obtain ⟨price,step⟩ := extract step (show (mark b.risk.raw).length = 16 by exact width ..)
  obtain ⟨index,step⟩ := extract step (show (field b.risk.raw 181 16).length = 16 by simp [field];omega)
  obtain ⟨qty,step⟩ := extract step (show (field b.ip.raw 57 8).length = 8 by simp [field];omega)
  obtain ⟨cash,step⟩ := extract step (show (field b.ip.raw 45 8).length = 8 by simp [field];omega)
  exact ⟨head,domain,id,epoch,revision,ip,gen,recSeq,sourceSeq,fundingEpoch,observed,price,index,
    qty,cash,DefaultPendingSlices.loss _ _ widths⟩

structure Pending (a risk : Raw) : Prop where
  unchanged : a.data.take 213 = risk.data.take 213
  status : field a 213 1 = [1]
  revision : field a 214 8 = encode 8 (advance risk 214)
  epoch : field a 222 8 = encode 8 (advance risk 222)
  sequence : field a 230 8 = encode 8 ((word risk 230).toNat + 1)
  holds : field a 238 4 = field risk 238 4
  isolated : byte a 242 = 1
  suffix : a.data.drop 243 = risk.data.drop 243

theorem pending (risk : Raw) (len : 243 ≤ risk.data.length) :
    Pending {risk with data := updated risk} risk := by
  let a := {risk with data := updated risk}
  have eq : a.data.drop 0 = updated risk := rfl
  unfold updated sequence at eq
  simp only [List.append_assoc] at eq
  obtain ⟨untouched,step⟩ := extract eq (show (risk.data.take 213).length = 213 by simp;omega)
  obtain ⟨flag,step⟩ := extract step (show ([1] : Bytes).length = 1 by rfl)
  obtain ⟨rev,step⟩ := extract step (width ..)
  obtain ⟨epoch,step⟩ := extract step (width ..)
  obtain ⟨seq,step⟩ := extract step (width ..)
  obtain ⟨cross,step⟩ := extract step (show (field risk 238 4).length = 4 by simp [field];omega)
  obtain ⟨isolated,tail⟩ := extract step (show ([1] : Bytes).length = 1 by rfl)
  refine ⟨untouched,flag,rev,epoch,seq,cross,?_,tail⟩
  change UInt8.ofNat (decode ((a.data.drop 242).take 1)) = 1
  rw [show (a.data.drop 242).take 1 = [1] from isolated]
  rfl

end Program.DefaultPendingBinding
