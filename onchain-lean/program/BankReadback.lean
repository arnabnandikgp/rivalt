import BankPreserve

namespace Program.BankReadback
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
variable {s t : SvmState} {p q len : Ptr} {a d : SerializedAccSpec} {xs : List SerializedAccSpec}
    {i j : Nat} {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

open BankPair BankWire BankPreserve
variable {out : Raw} {data : Bytes}

theorem secondData (sz : out.data.length = (second s p a d).data.length)
    (same : ∃ bytes, out = {second s p a d with data := bytes})
    (eff : OwnerOutput.Effects s t (OwnerEntry.parent p [a,d]) out) : second t p a d = out := by
  obtain ⟨xs,rfl⟩ := same
  have eq := BankWire.readback _ _ _ eff.1
  rw [sz] at eq
  change bytes t (OwnerEntry.parent p [a,d]) (bytes s (OwnerEntry.parent p [a,d]) d.dataLen.toNat).length = xs at eq
  rw [length] at eq
  exact congrArg (fun v => {second s p a d with data := v}) eq

theorem request (m out : Raw) (ix : Bytes) (time : Int)
    (ok : Venue.Owner.delegate m ix time = some out) (sz : m.data.length = 1698) (len : ix.length = 49)
    (k n : Nat) (room : k+n ≤ 41) :
    read out.data (109+k) n = read ix (8+k) n := by
  have same := (Venue.Owner.delegateReadback ok sz len).2.2.1
  have eq := congrArg (fun ys => (ys.drop k).take n) same
  simpa only [Wire.read,List.drop_take,List.take_take,Nat.min_eq_left (by omega : n ≤ 41-k),List.drop_drop] using congrArg decode eq

open BankPair BankWire
variable (h : Invocation s p a d 49 r)
    (tag : (message s p [a,d] 49).take 8 = OwnerGrant.tag)
    (time : s.unixTimestamp.toBitVec.toInt = now.time)
include h tag time

theorem delegation (op : Owner.entry p s = .ok () t) :
    let ix := message s p [a,d] 49
    let original := second s p a d
    let out := second t p a d
    Preserved s t p a d 49 ∧
    OwnerContract.Delegated r now (first s p a d) original ix ([first t p a d,out],[]) ∧
    (word out 101).toNat = (word original 101).toNat+1 ∧
    out.data.take 101 = original.data.take 101 ∧ out.data.drop 150 = original.data.drop 150 ∧
    (∀ k n, k+n ≤ 41 → read out.data (109+k) n = read ix (8+k) n) ∧
    OwnerBook.Preserved [first s p a d,original] [first t p a d,out] ∧
    OwnerEvents.traceOf t = OwnerEvents.traceOf s := by
  obtain ⟨_,_,out,active,ok,eff,book,trace⟩ := BankGrant.committed h tag time op
  have link := (BankPair.inputs h).1
  have len : (message s p [a,d] 49).length = 49 := link.length
  obtain ⟨sz,front,_,back,rev⟩ := Venue.Owner.delegateReadback ok link.size len
  obtain ⟨valid,k,inc,eq⟩ := Venue.Owner.delegate_iff.mp ok
  have margin := secondData sz ⟨_,eq⟩ eff
  have post := pair h eff
  dsimp only
  rw [post.owner,margin]
  exact ⟨post,⟨active,valid,k,inc,by rw [eq]⟩,rev,front,back,
    request _ _ _ _ ok link.size len,book,trace⟩

end Program.BankReadback
