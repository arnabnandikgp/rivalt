import AdlPermitRent

namespace Program.AdlPermitBinding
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

def optionWidth (msg : Bytes) : Nat := if named msg then 33 else 1

theorem optionSize (f : AdlPermitBytes.Facts b msg) : (optionBytes msg).length = optionWidth msg := by
  by_cases yes : named msg = true
  · have := f.option yes
    simp [optionBytes,optionWidth,yes];omega
  · simp [optionBytes,optionWidth,yes]

theorem extract {data x y : Bytes} {i n : Nat}
    (before : data.drop i = x ++ y) (size : x.length = n) :
    (data.drop i).take n = x ∧ data.drop (i+n) = y :=
  ⟨by rw [before,List.take_left' size],by rw [←List.drop_drop,before,List.drop_left' size]⟩

/-- The Borsh option shifts the keeper and all later fields by exactly
32 bytes. The digest is part of the event, not a permit field. -/
structure Bound (a : Raw) (msg : Bytes) (b : Bundle) (k : UInt8) : Prop where
  header : field a 0 10 = encode 8 0x234f8202b80cb908 ++ [7,k]
  domain : field a 10 32 = address b.d
  market : field a 42 4 = mid b
  evidence : field a 46 32 = address b.e
  guardian : field a 78 32 = address b.role
  receiver : field a 110 (optionWidth msg) = optionBytes msg
  keeper : field a (110+optionWidth msg) 32 = (msg.drop 16).take 32
  nonce : field a (142+optionWidth msg) 8 = (msg.drop 8).take 8
  expiry : field a (150+optionWidth msg) 8 = (msg.drop 48).take 8
  generation : field a (158+optionWidth msg) 8 = field b.ip.raw 129 8
  policy : field a (166+optionWidth msg) 8 = field b.risk.raw 214 8
  unused : field a (174+optionWidth msg) 1 = [0]
  padding : a.data.drop (175+optionWidth msg) = if named msg then [] else Creation.zeros 32

theorem bound (h : admitCase rt slot msg b rest k) :
    Bound (output rt msg b k).dst.raw msg b k := by
  let a := (output rt msg b k).dst.raw
  have facts := AdlPermitBytes.facts h
  have len := facts.len
  have widths := AdlPermitFields.width h.2.2.1
  have market := widths.m
  have ip := widths.ip
  have risk := widths.risk
  have eq : a.data.drop 0 = permit msg b k := rfl
  unfold permit at eq
  simp only [List.append_assoc] at eq
  obtain ⟨header,step⟩ := extract eq (width ..)
  obtain ⟨schema,step⟩ := extract step (show [7,k].length = 2 by rfl)
  have head : field a 0 10 = encode 8 0x234f8202b80cb908 ++ [7,k] := by
    rw [field,AdlPermitBytes.split _ 0 8 2,header,schema]
  obtain ⟨domain,step⟩ := extract step (show (address b.d).length = 32 by exact width ..)
  obtain ⟨id,step⟩ := extract step (show (mid b).length = 4 by simp [mid,field];omega)
  obtain ⟨evidence,step⟩ := extract step (show (address b.e).length = 32 by exact width ..)
  obtain ⟨guardian,step⟩ := extract step (show (address b.role).length = 32 by exact width ..)
  obtain ⟨option,step⟩ := extract step (optionSize facts)
  obtain ⟨keeper,step⟩ := extract step (show ((msg.drop 16).take 32).length = 32 by simp;omega)
  obtain ⟨nonce,step⟩ := extract step (show ((msg.drop 8).take 8).length = 8 by simp;omega)
  obtain ⟨expiry,step⟩ := extract step (show ((msg.drop 48).take 8).length = 8 by simp;omega)
  obtain ⟨gen,step⟩ := extract step (show (field b.ip.raw 129 8).length = 8 by simp [field];omega)
  obtain ⟨policy,step⟩ := extract step (show (field b.risk.raw 214 8).length = 8 by simp [field];omega)
  obtain ⟨unused,padding⟩ := extract step (show [(0:UInt8)].length = 1 by rfl)
  refine ⟨head,domain,id,evidence,guardian,option,keeper,?_,?_,?_,?_,?_,?_⟩
  · rw [show 142+optionWidth msg = 110+optionWidth msg+32 by omega];exact nonce
  · rw [show 150+optionWidth msg = 110+optionWidth msg+32+8 by omega];exact expiry
  · rw [show 158+optionWidth msg = 110+optionWidth msg+32+8+8 by omega];exact gen
  · rw [show 166+optionWidth msg = 110+optionWidth msg+32+8+8+8 by omega];exact policy
  · rw [show 174+optionWidth msg = 110+optionWidth msg+32+8+8+8+8 by omega];exact unused
  · rw [show 175+optionWidth msg = 110+optionWidth msg+32+8+8+8+8+1 by omega];exact padding

end Program.AdlPermitBinding
