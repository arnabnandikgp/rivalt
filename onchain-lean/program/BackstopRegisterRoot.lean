import BackstopRegisterRule
import ProducerMarginWrite
import ProducerLevel
import FundChunk

namespace Program.BackstopRegisterRoot
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BackstopRegisterRule
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {f : Fixed} {k : Bumps}
open ProducerRegistration (marginData)
open Governance (asBytes)
open Creation (zeros)
open CreateMarginStore (Apart)

theorem change {a b : Bytes} (len : a.length = 79) :
    put (put (a ++ [1] ++ zeros 21 ++ b) 79 [2]) 99 (encode 2 1) =
      a ++ [2] ++ zeros 19 ++ encode 2 1 ++ b := by
  have sub {p q x y : Bytes} {i : Nat} (sz : p.length = i) (same : x.length = y.length) :
      put (p ++ x ++ q) i y = p ++ y ++ q := by
    rw [put,← sz,← same,← List.length_append,List.drop_left,List.append_assoc p x,List.take_left]
  have first : a ++ [1] ++ zeros 21 ++ b = a ++ [1] ++ (zeros 21 ++ b) := List.append_assoc ..
  have tail : a ++ [2] ++ (zeros 21 ++ b) = a ++ [2] ++ zeros 19 ++ [0,0] ++ b := by
    simp only [List.append_assoc]
    rfl
  rw [first,sub (x:=[1]) (y:=[2]) len rfl,tail,sub (x:=[0,0]) (y:=encode 2 1) (p:=a ++ [2] ++ zeros 19) (i:=99) (by simp [len,zeros]) (by rw [width];rfl)]

theorem written {o d r : Ptr}
    (im : BytesAt s (AccountView.dataPtr r) (zeros 1698))
    (x : BytesAt s (AccountView.keyPtr d) (asBytes f.dom.raw.account.key))
    (y : BytesAt s (AccountView.keyPtr o) (asBytes f.o.raw.account.key))
    (id : BytesAt s (ix+8) ((msg.drop 8).take 4)) (wide : 12 ≤ msg.length)
    (dx : Apart (AccountView.dataPtr r) (AccountView.keyPtr d) 1698 32)
    (dy : Apart (AccountView.dataPtr r) (AccountView.keyPtr o) 1698 32)
    (di : Apart (AccountView.dataPtr r) (ix+8) 1698 4) (b : UInt8) :
    ∃ post, BackstopRegister.rootData r d o ix b s = .ok () post ∧
      FundChunk.Chunk s post (AccountView.dataPtr r) 1698 (margin msg f b) := by
  obtain ⟨v,act,h⟩ := ProducerMarginWrite.written (dom := f.dom.raw) (o := f.o.raw)
    im x y id wide dx dy di b
  let a := MakerExitRequest.marginTag ++ [7,b] ++ asBytes f.dom.raw.account.key ++
    asBytes f.o.raw.account.key ++ MakerInitRule.part msg 8 4 ++ [0]
  have size : a.length = 79 := by
    simp [a,MakerExitRequest.marginTag,MakerInitRule.part,asBytes,width]
    omega
  have len : (marginData f.dom.raw f.o.raw msg b).length = 1698 := by
    simp only [marginData,MakerExitRequest.marginTag,MakerInitRule.part,asBytes,width,
      List.length_append,List.length_cons,List.length_nil,List.length_replicate,
      List.length_take,List.length_drop]
    omega
  have step := StoreImage.byte h.data 79 2 (by omega)
  have mid := (overwrite (marginData f.dom.raw f.o.raw msg b) [2] 79 (by simp [len])).1
  have last := OwnerDual.half step.data 99 1 (by omega)
  have fin := (overwrite (put (marginData f.dom.raw f.o.raw msg b) 79 [2]) (encode 2 1) 99 (by rw [width,mid,len];decide)).1
  have result := StoreImage.compose (StoreImage.compose h step mid.symm) last fin.symm
  have same : marginData f.dom.raw f.o.raw msg b =
      a ++ [1] ++ zeros 21 ++ (encode 8 1 ++ zeros 1589) := by
    simp only [a,marginData,List.append_assoc];rfl
  rw [same,show (1:UInt16).toNat = 1 by rfl,change size] at result
  have out : margin msg f b = a ++ [2] ++ zeros 19 ++ encode 2 1 ++ (encode 8 1 ++ zeros 1589) := by
    simp only [a,margin,List.append_assoc];rfl
  rw [← out] at result
  refine ⟨_,?_,?_,result,ProducerLevel.margin r d o ix b s () v act⟩
  · simp only [BackstopRegister.rootData,Bind.bind,SolanaM.bind,act];rfl
  · rw [out]
    simp only [List.length_append,List.length_cons,List.length_nil,size,zeros,width,List.length_replicate]

end Program.BackstopRegisterRoot
