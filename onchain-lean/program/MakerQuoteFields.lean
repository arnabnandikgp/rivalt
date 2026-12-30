import MakerQuoteOutcome

namespace Program.MakerQuoteFields
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteRoute (gate prepare Select update)
open MakerQuoteBank (Context)
open MakerWire (row)
open MakerDynamic (data)
open BankWire (message)
open GovernInput GovernCheck
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
  {e : MakerRule.Env} {keys : Nat → Key}
variable (h : Context s p xs len e keys)
open MakerQuoteSigned (Expected decision)
open MakerQuoteReply (Returned)
variable {bs : Bytes} {code : Ptr}
open MakerQuoteRule (order capacity cost response)
open MakerInitRule (part)

def Detail (b r : Raw) (msg bs : Bytes) (e : MakerRule.Env) :=
  let o := order msg r
  bs.length = 166 ∧ bs.take 134 = part msg 8 134 ∧
    Wire.read bs 134 8 = Wire.read r.data 50 8 ∧
    Wire.read bs 142 8 = (MakerQuoteTotal.gross b.data o o.lots).toNat ∧
    Wire.read bs 150 8 + o.lots = capacity b.data o ∧ Wire.read bs 158 8 = o.anchor ∧
    o.lots ≤ Wire.read bs 142 8 ∧ Wire.read bs 142 8 ≤ o.lots*1000000 ∧
    MakerLifetime.Fresh b r e.slot.toNat e.unix

theorem fields {b r : Raw} {msg : Bytes} (ok : MakerQuoteRule.quote e msg [b,r] = some bs)
    (size : 142 ≤ msg.length) : Detail b r msg bs e := by
  obtain ⟨eq,len,time,valid⟩ := MakerQuoteLimits.shape ok
  let o := order msg r
  have h := (MakerQuoteReady.criteria.mp valid).1
  have qty : o.lots ≤ capacity b.data o := h.room
  have cap : capacity b.data o ≤ 100000000 := by
    have depth := (MakerShape.bounded (MakerQuoteReady.ladder h)).1
    rw [MakerQuoteRoom.exact]
    exact Nat.le_trans (Nat.min_le_left _ _) (Nat.le_trans (Nat.sub_le _ _) depth)
  let head := part msg 8 134
  let seq := encode 8 (Wire.read r.data 50 8)
  let amount := encode 8 (cost b.data o o.lots).toNat
  let room := encode 8 (capacity b.data o-o.lots)
  let anchor := encode 8 o.anchor
  have hi : o.anchor ≤ 1000000 := h.high
  have terms : bs = head ++ seq ++ amount ++ room ++ anchor := eq
  have widthEq : head.length = 134 := by simp [head,part];omega
  have echo : bs.take 134 = head := by
    rw [terms];simp only [List.append_assoc,List.take_left' widthEq]
  have num : Wire.read bs 134 8 = Wire.read r.data 50 8 :=
    MakerFields.atWord head (amount ++ room ++ anchor) widthEq
      (by rw [terms];simp only [seq,List.append_assoc]) (OwnerDelegate.readBound _ _ 8)
  obtain ⟨sum,lo,up⟩ := MakerQuoteTotal.quote (o := o) valid
  have value : Wire.read bs 142 8 = (cost b.data o o.lots).toNat :=
    MakerFields.atWord (head ++ seq) (room ++ anchor) (by simp [seq,widthEq,width])
      (by rw [terms];simp only [amount,List.append_assoc]) (by omega)
  have left : Wire.read bs 150 8 = capacity b.data o-o.lots :=
    MakerFields.atWord (head ++ seq ++ amount) anchor (by simp [seq,amount,widthEq,width])
      (by rw [terms];simp only [room,List.append_assoc]) (by omega)
  have last : Wire.read bs 158 8 = o.anchor :=
    MakerFields.atWord (head ++ seq ++ amount ++ room) [] (by simp [seq,amount,room,widthEq,width])
      (by rw [terms];simp only [anchor,List.append_nil]) (by omega)
  exact ⟨len,echo,num,value.trans sum,by rw [left,Nat.sub_add_cancel qty],last,
    by rw [value];exact lo,by rw [value];exact up,time⟩

include h in
theorem detail (yes : Expected s p xs len e keys bs) :
    Detail (row s p xs 0) (row s p xs 1) (message s p xs len) bs e := by
  obtain ⟨two,_,_,ready,_⟩ := (decision h).mp yes
  have ok := yes.2
  rw [MakerQuoteSigned.rows two] at ok
  exact fields ok (by rw [message,BankWire.length];exact ready.2.2.1)

end Program.MakerQuoteFields
