import BankFlat
import BankNoUse

namespace Program.BankExit
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankPair BankCalls BankMandate
variable {a d : SerializedAccSpec} {r : Runtime} {m o out : Raw} {who : Key}
    {time : Int} {bit : UInt8} {seq : UInt64}

/-! Closing writes only a flag and sequence. Every occupied slot
remains neutral even when valued at another market's price and index. -/
def Retired (m out : Raw) :=
  byte out 82 = 1 ∧ (word out 101).toNat = (word m 101).toNat + 1 ∧
  BankPolicy.empty m ∧ BankPolicy.empty out

theorem stillEmpty (clear : BankPolicy.empty m)
    (keep : ∀ j n, (j+n ≤ 82 ∨ 83 ≤ j) → (j+n ≤ 101 ∨ 109 ≤ j) →
      read out.data j n = read m.data j n) :
    BankPolicy.empty out := by
  have suffix (j n : Nat) (hi : 109 ≤ j) : read out.data j n = read m.data j n :=
    keep j n (.inr (by omega)) (.inr hi)
  have count := suffix 150 4 (by decide)
  obtain ⟨kind,cash,child,held,session,all⟩ := clear
  refine ⟨?_,?_,?_,?_,?_,?_⟩
  · rw [byte,keep 79 1 (by decide) (by decide)]
    exact kind
  · rw [word,keep 83 8 (by decide) (by decide)]
    exact cash
  · rw [keep 99 2 (by decide) (by decide)]
    exact child
  · rw [word,keep 91 8 (by decide) (by decide)]
    exact held
  · rw [word,count,suffix _ 8 (by omega)]
    exact session
  · rw [count]
    intro i hi
    have h := all i hi
    unfold OwnerFrame.Unencumbered
    rw [suffix _ 8 (by omega),suffix _ 16 (by omega),suffix _ 16 (by omega),
      suffix _ 16 (by omega),suffix _ 16 (by omega),suffix _ 8 (by omega),suffix _ 4 (by omega)]
    exact h

theorem retired (h : Context s p a d 8 r)
    (tag : message s p [a,d] 8 = OwnerRetire.closeTag) (ok : Owner.entry p s = .ok () t) :
    Retired (second s p a d) (second t p a d) := by
  obtain ⟨one,two,size,_⟩ := BankCalls.committed h ok
  have link := invocation h one two size
  obtain ⟨_,clear,_⟩ := (BankPolicy.retire link tag).mp ⟨t,ok⟩
  obtain ⟨_,_,flag,rev,_,_,keep,_⟩ := BankRetire.closed link tag ok
  exact ⟨flag,rev,clear,stillEmpty clear keep⟩

theorem inactive (h : Retired m out) (height : Nat) :
    (∀ signer, ¬ BankOwnerUse.Required signer out) ∧
    BankUse.route out who time seq = false ∧ BankUse.openOrder out who time = false ∧
    BankUse.requestProfit out who time height = false :=
  ⟨fun _ => BankNoUse.denied h.1,BankUse.closed h.1 height⟩

open AttachmentRisk

def Neutral (m : Raw) (book : Book) :=
  Portfolio.capacity (word m 83).toNat (word m 91).toNat (rows book m) = 0 ∧
  ∀ mid, total book m mid lots = 0 ∧ total book m mid marked = 0 ∧ total book m mid contribution = 0

theorem balanced (h : Retired m out) (book : Book) :
    Neutral m book ∧ Neutral out book :=
  ⟨⟨BankFlat.flat h.2.2.1 book,BankFlat.markets h.2.2.1 book⟩,
    ⟨BankFlat.flat h.2.2.2 book,BankFlat.markets h.2.2.2 book⟩⟩

end Program.BankExit
