import MakerInitCalls

namespace Program.MakerInitBinding
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerInitRule GovernInput
variable {s t u w : SvmState} {owner book price ix buf : Ptr} {rt : MakerInitRule.Runtime}
    {who b a : Raw} {msg : Bytes} {bb pb : UInt8}

open Governance (asBytes)
variable {y : Bytes}

/-- Fields compared in the clearing reader, in their serialized widths.
The producer is the program used for both canonical address responses. -/
structure Registration where
  producer : Key
  owner : Key
  domain : Key
  market : Key
  capital : Key
  id : UInt32

def agrees (r : Registration) (rt : MakerInitRule.Runtime) (who : Raw) (msg : Bytes) :=
  r.producer = rt.program ∧ r.owner = who.account.key ∧
  asBytes r.domain = part msg 40 32 ∧ asBytes r.market = part msg 72 32 ∧
  asBytes r.capital = part msg 8 32 ∧ encode 4 r.id.toNat = part msg 104 4

def binds (r : Registration) (rt : MakerInitRule.Runtime) (b a : Raw) (bb pb : UInt8) :=
  r.producer = rt.program ∧ b.account.program = r.producer ∧ a.account.program = r.producer ∧
  b.data.length = 619 ∧ a.data.length = 82 ∧
  b.data.take 10 = bookTag ++ [1,bb] ∧ a.data.take 10 = priceTag ++ [1,pb] ∧
  part b.data 10 32 = asBytes r.owner ∧ part b.data 42 32 = asBytes r.domain ∧
  part b.data 74 32 = asBytes r.market ∧ part b.data 106 32 = asBytes r.capital ∧
  part b.data 138 4 = encode 4 r.id.toNat ∧ part a.data 10 32 = asBytes b.account.key ∧
  rt.find [[98,111,111,107],asBytes r.owner,asBytes r.capital] = some (b.account.key,bb) ∧
  rt.find [[112,114,105,99,101],asBytes b.account.key] = some (a.account.key,pb)

theorem split :
    part msg 40 64 = part msg 40 32 ++ part msg 72 32 := by
  unfold part
  have join := List.take_add (i := 32) (j := 32) (l := msg.drop 40)
  rw [List.drop_drop] at join
  exact join

theorem keys (x o d m c id rest : Bytes)
    (hx : x.length = 10) (ho : o.length = 32) (hd : d.length = 32)
    (hm : m.length = 32) (hc : c.length = 32) (hi : id.length = 4) :
    let row := x ++ o ++ d ++ m ++ c ++ id ++ rest
    row.take 10 = x ∧ part row 10 32 = o ∧ part row 42 32 = d ∧ part row 74 32 = m ∧
    part row 106 32 = c ∧ part row 138 4 = id := by
  dsimp only
  have a : (x ++ o).length = 42 := by rw [List.length_append,hx,ho]
  have b : (x ++ o ++ d).length = 74 := by rw [List.length_append,a,hd]
  have e : (x ++ o ++ d ++ m).length = 106 := by rw [List.length_append,b,hm]
  have f : (x ++ o ++ d ++ m ++ c).length = 138 := by rw [List.length_append,e,hc]
  unfold part
  refine ⟨?_,?_,?_,?_,?_,?_⟩
  · simp only [List.append_assoc]
    exact List.take_left' hx
  · simp only [List.append_assoc]
    rw [List.drop_left' hx,List.take_left' ho]
  · rw [List.append_assoc _ id,List.append_assoc _ c,List.append_assoc _ m,List.append_assoc _ d,
      List.drop_left' a,List.take_left' hd]
  · rw [List.append_assoc _ id,List.append_assoc _ c,List.append_assoc _ m,
      List.drop_left' b,List.take_left' hm]
  · rw [List.append_assoc _ id,List.append_assoc _ c,List.drop_left' e,List.take_left' hc]
  · rw [List.append_assoc _ id,List.drop_left' f,List.take_left' hi]

theorem sequence (b : Raw) (pb : UInt8) : Wire.read (priceData b pb) 50 8 = 0 := by
  rw [Wire.read,show 50 = 42+8 by rfl,← List.drop_drop,MakerInitImage.initialized]
  rfl

theorem registration (size : 577 ≤ msg.length) (r : Registration)
    (ownerB : b.account.program = rt.program) (ownerP : a.account.program = rt.program)
    (newB : b.data = bookData who msg bb) (newP : a.data = priceData b pb)
    (lookup : rt.find (MakerInitRule.bookSeeds who msg) = some (b.account.key,bb))
    (next : rt.find (MakerInitRule.priceSeeds b) = some (a.account.key,pb)) :
    binds r rt b a bb pb ↔ agrees r rt who msg := by
  obtain ⟨lb,lp,_⟩ := MakerInitRule.lengths size who b bb pb
  have original := newB
  rw [bookData,split,← List.append_assoc _ (part msg 40 32) (part msg 72 32),
    List.append_assoc _ (encode 8 1),List.append_assoc _ (part msg 537 40)] at original
  have fields := keys (bookTag ++ [1,bb]) (asBytes who.account.key)
    (part msg 40 32) (part msg 72 32) (part msg 8 32) (part msg 104 4)
    (part msg 537 40 ++ (encode 8 1 ++ part msg 108 429))
    rfl (width ..) (by simp [part];omega) (by simp [part];omega)
    (by simp [part];omega) (by simp [part];omega)
  rw [← original] at fields
  obtain ⟨tag,o,d,m,c,i⟩ := fields
  have pt : a.data.take 10 = priceTag ++ [1,pb] := by
    rw [newP,priceData,List.append_assoc _ (asBytes b.account.key)]
    exact List.take_left' rfl
  have link : part a.data 10 32 = asBytes b.account.key := by
    rw [newP,part,priceData,List.append_assoc _ (asBytes b.account.key),
      List.drop_left' (show (priceTag ++ [1,pb]).length = 10 by rfl)]
    exact List.take_left' (width ..)
  constructor
  · rintro ⟨pr,_,_,_,_,_,_,oo,dd,mm,cc,ii,_⟩
    have eq := congrArg decode (oo.symm.trans o)
    simp only [asBytes,roundTrip _ _ (show r.owner.toNat < 256^32 from r.owner.isLt),
      roundTrip _ _ (show who.account.key.toNat < 256^32 from who.account.key.isLt)] at eq
    exact ⟨pr,BitVec.toNat_inj.mp eq,dd.symm.trans d,mm.symm.trans m,cc.symm.trans c,ii.symm.trans i⟩
  · rintro ⟨pr,oo,dd,mm,cc,ii⟩
    refine ⟨pr,ownerB.trans pr.symm,ownerP.trans pr.symm,by rw [newB,lb],by rw [newP,lp],
      tag,pt,by rw [oo,o],d.trans dd.symm,m.trans mm.symm,c.trans cc.symm,i.trans ii.symm,link,?_,next⟩
    rw [oo,cc]
    exact lookup

end Program.MakerInitBinding
