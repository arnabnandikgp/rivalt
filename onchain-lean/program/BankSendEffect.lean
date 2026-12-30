import BankSendShape

namespace Program.BankSendEffect
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open AttachmentRisk Portfolio
variable {m d src dst o : Raw} {r : Runtime} {n : UInt64} {now : RiskWire.Clock} {es : List Bytes}

def allowed (r : Runtime) (o m d : Raw) (n : UInt64) :=
  OwnerContract.Active r o m ∧ OwnerContract.Active r o d ∧ m.account.key ≠ d.account.key ∧
    key m 10 = key d 10 ∧ OwnerContract.Clear m ∧ BankSpend.funded (word m 83) (word d 83) n ∧
    BankPolicy.room m ∧ BankPolicy.room d

theorem specification : (∃ z, OwnerContract.Sent r now o m d n z) ↔ allowed r o m d n := by
  rw [allowed,BankSpend.fits,BankPolicy.revision,BankPolicy.revision]
  constructor
  · rintro ⟨_,first,second,diff,domain,free,l,t,a,b,pay,sa,sb,_⟩
    exact ⟨first,second,diff,domain,free,⟨l,t,pay⟩,⟨a,sa⟩,b,sb⟩
  rintro ⟨first,second,diff,domain,free,⟨l,t,pay⟩,⟨a,sa⟩,b,sb⟩
  exact ⟨_,first,second,diff,domain,free,l,t,a,b,pay,sa,sb,rfl⟩

def funds (book : Book) (m : Raw) :=
  capacity (word m 83).toNat (word m 91).toNat (rows book m)

/- Preserve the entire row list, including a recipient's occupied positions.
Neither its pending charges nor its reservations can be released by a credit. -/
structure Side (m after : Raw) : Prop where
  frame : BankSpend.framed m after
  held : word after 91 = word m 91
  slots : Membership.slots after = Membership.slots m
  exposure : OwnerBook.exposure after = OwnerBook.exposure m
  markets : ∀ book mid f, total book after mid f = total book m mid f
  revision : (word after 101).toNat = (word m 101).toNat + 1
  capacity : ∀ book, funds book after - funds book m =
    ((word after 83).toNat : Int) - (word m 83).toNat

theorem side {balance seq : UInt64} (ms : m.data.length = 1698)
    (rev : seq.toNat = (word m 101).toNat + 1) :
    let post := Venue.Owner.withWord (Venue.Owner.withWord m 83 balance) 101 seq
    Side m post ∧ word post 83 = balance := by
  have ⟨cash,revision,held,_,tail⟩ := Venue.Owner.cashReadback m balance seq ms
  have eq := OwnerBook.sameSlots (x := Venue.Owner.withWord (Venue.Owner.withWord m 83 balance) 101 seq)
    (y := m) (by simpa only [List.drop_drop] using congrArg (List.drop 41) tail)
  refine ⟨⟨BankSpend.frame _ _ ms,held,eq,(OwnerBook.movedMargin m balance seq ms).1,?_,?_,?_⟩,cash⟩
  · intro book mid f
    simp only [total,rows,eq]
  · rw [revision,rev]
  intro book
  simp only [funds,Portfolio.capacity,rows,eq,held]
  omega

structure Effect (m d src dst : Raw) (n : UInt64) : Prop where
  source : Side m src
  destination : Side d dst
  paid : OwnerContract.Paid (word m 83) (word d 83) n (word src 83) (word dst 83)
  totalCash : (word src 83).toNat + (word dst 83).toNat = (word m 83).toNat + (word d 83).toNat
  clear : OwnerContract.Clear m ∧ OwnerContract.Clear src
  available : ∀ book, funds book m = (word m 83).toNat ∧ funds book src = (word src 83).toNat ∧
    funds book src + n.toNat = funds book m ∧ funds book dst = funds book d + n.toNat

theorem effect (ok : OwnerContract.Sent r now o m d n ([o,src,dst],es)) : Effect m d src dst n := by
  obtain ⟨first,second,_,_,free,l,t,a,b,pay,sa,sb,images⟩ := ok
  obtain ⟨_,tail⟩ := List.cons.inj (Prod.mk.inj images).1
  obtain ⟨left,right⟩ := List.cons.inj tail
  have ⟨source,cash⟩ : Side m src ∧ word src 83 = l := by
    rw [left];exact side first.2.2.2.1 sa
  have ⟨dest,credit⟩ : Side d dst ∧ word dst 83 = t := by
    rw [(List.cons.inj right).1];exact side second.2.2.2.1 sb
  have after := BankSpend.staysClear source.frame free
  rw [← cash,← credit] at pay
  refine ⟨source,dest,pay,?_,⟨free,after⟩,?_⟩
  · unfold OwnerContract.Paid at pay
    omega
  intro book
  refine ⟨BankSpend.flat free book,BankSpend.flat after book,?_⟩
  have less := source.capacity book
  have more := dest.capacity book
  unfold OwnerContract.Paid at pay
  omega

end Program.BankSendEffect
