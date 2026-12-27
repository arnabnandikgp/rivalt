import Venue.RiskWire

/-! Owner instructions in the unified custody profile. Margin data includes
room for 16 slots. The session follows the populated slots, not the padding. -/
namespace Venue.Owner
open CashAccounts CashEntry CashWire Wire RiskWire

def margin (r : Runtime) (owner m : Raw) : Bool :=
  owner.signer && m.account.writable && m.account.program == r.clearing &&
  m.data.length == 1698 && m.data.take 8 == [152,17,142,195,80,196,161,48] &&
  byte m 8 == 7 && byte m 82 == 0 && read m.data 150 4 ≤ 16 && key m 42 == owner.account.key &&
  r.derive (.margin owner.account.key (UInt32.ofNat (read m.data 74 4))) (byte m 9) == some m.account.key

def isolated (r : Runtime) (owner m p : Raw) : Bool :=
  margin r owner m && byte m 78 == 0 && byte m 79 == 0 &&
  p.account.writable && p.account.program == r.clearing &&
  p.data.length == 157 && p.data.take 8 == [103,169,71,192,114,182,83,62] &&
  byte p 8 == 7 && byte p 44 == 0 && key p 10 == m.account.key &&
  r.derive (.isolated m.account.key (UInt32.ofNat (read p.data 53 4))
    (UInt16.ofNat (read p.data 42 2))) (byte p 9) == some p.account.key

def clear (m : Raw) : Bool :=
  let n := read m.data 150 4
  word m 91 == 0 && word m (154 + 96*n) == 0 && (List.range n).all (slotClear m)

def flat (p : Raw) : Bool := read p.data 57 72 == 0 && read p.data 137 12 == 0

theorem clear_iff (m : Raw) :
    clear m = true ↔ word m 91 = 0 ∧ word m (154 + 96*read m.data 150 4) = 0 ∧
      ∀ i, i < read m.data 150 4 → slotClear m i = true := by
  simp [clear, and_assoc]

def withWord (a : Raw) (off : Nat) (x : UInt64) : Raw := {a with data := write64 a.data off x}

def closeMargin (m : Raw) : Option Raw := do
  guard (byte m 79 == 0 && clear m && word m 83 == 0 && read m.data 99 2 == 0)
  let seq ← Transfer.next (word m 101)
  return {m with data := put (write64 m.data 101 seq) 82 [1]}

def closeIsolated (m p : Raw) : Option (Raw × Raw) := do
  guard (word p 45 == 0 && flat p && 0 < read m.data 99 2)
  let generation ← Transfer.next (word p 129)
  let seq ← Transfer.next (word m 101)
  return ({m with data := put (write64 m.data 101 seq) 99 (encode 2 (read m.data 99 2 - 1))},
          {p with data := put (write64 p.data 129 generation) 44 [1]})

def permits (maker : Bool) (key : Key) (expiry now : Int) (flags : UInt8) : Bool :=
  if flags == 0 then key == 0 && expiry == 0 else
    flags &&& (if maker then 240 else 248) == 0 && key != 0 && now < expiry

def delegate (m : Raw) (ix : Bytes) (now : Int) : Option Raw := do
  let address := BitVec.ofNat 256 (read ix 8 32)
  let expiry := signed ix 40 8
  let flags := UInt8.ofNat (read ix 48 1)
  guard (permits (byte m 79 == 1) address expiry now flags)
  let seq ← Transfer.next (word m 101)
  return {m with data := put (write64 m.data 101 seq) 109 (ix.drop 8)}

theorem permissions (maker : Bool) (k : Key) (expiry now : Int) (flags : UInt8) :
    permits maker k expiry now flags = true ↔
      (flags = 0 ∧ k = 0 ∧ expiry = 0) ∨
      (0 < flags ∧ flags ≤ (if maker then 15 else 7) ∧ k ≠ 0 ∧ now < expiry) := by
  have mask : ∀ f : UInt8,
      ((f &&& 240) = 0 ↔ f ≤ 15) ∧ ((f &&& 248) = 0 ↔ f ≤ 7) := by decide
  cases maker <;> simp [permits, (mask flags).1, (mask flags).2] <;> grind

theorem retireMargin {m post : Raw} :
    closeMargin m = some post ↔ byte m 79 = 0 ∧ clear m ∧ word m 83 = 0 ∧
      read m.data 99 2 = 0 ∧ ∃ seq : UInt64, seq.toNat = (word m 101).toNat + 1 ∧
      post = {m with data := put (write64 m.data 101 seq) 82 [1]} := by
  simp [closeMargin, Option.bind_eq_some_iff, guard, Transfer.next_iff]
  grind

theorem retirePosition {m p a b : Raw} :
    closeIsolated m p = some (a,b) ↔ word p 45 = 0 ∧ flat p ∧ 0 < read m.data 99 2 ∧
      ∃ g seq : UInt64, g.toNat = (word p 129).toNat + 1 ∧ seq.toNat = (word m 101).toNat + 1 ∧
      a = {m with data := put (write64 m.data 101 seq) 99 (encode 2 (read m.data 99 2 - 1))} ∧
      b = {p with data := put (write64 p.data 129 g) 44 [1]} := by
  simp [closeIsolated, Option.bind_eq_some_iff, guard, Transfer.next_iff]
  grind

def shares (r : Runtime) (owner m d : Raw) : Bool :=
  margin r owner m && margin r owner d && m.account.key != d.account.key &&
    key m 10 == key d 10 && clear m

structure Change where
  first : Raw
  second : Raw
  log : Bytes

def internal (owner m d : Raw) (slot n : UInt64) : Option Change := do
  let (left, right) ← Transfer.move Custody.limit (word m 83) (word d 83) n
  let a ← Transfer.next (word m 101)
  let b ← Transfer.next (word d 101)
  let e : Movement := ⟨7,key m 10,slot,a,3,owner.account.key,m.account.key,d.account.key,n,left,right⟩
  return ⟨withWord (withWord m 83 left) 101 a, withWord (withWord d 83 right) 101 b, movement e⟩

def movePosition (owner m p : Raw) (slot n : UInt64) (into : Bool) : Option Change := do
  guard (clear m && flat p)
  let src := if into then word m 83 else word p 45
  let dst := if into then word p 45 else word m 83
  let (left, right) ← Transfer.move Custody.limit src dst n
  let seq ← Transfer.next (word m 101)
  let e : Movement := ⟨7,key m 10,slot,seq,2,owner.account.key,
    if into then m.account.key else p.account.key, if into then p.account.key else m.account.key,
    n,left,right⟩
  return ⟨withWord (withWord m 83 (if into then left else right)) 101 seq,
    withWord p 45 (if into then right else left), movement e⟩

def dispatch (r : Runtime) (now : Clock) (ix : Bytes) (xs : List Raw) : Option (List Raw × List Bytes) := do
  let tag := ix.take 8
  let n := UInt64.ofNat (read ix 8 8)
  let slot := UInt64.ofNat now.slot
  match xs with
  | [owner, m] =>
    guard (margin r owner m)
    if tag == [235,101,189,179,81,132,201,101] && ix.length == 8 then
      return ([owner, ← closeMargin m], [])
    guard (tag == [242,30,46,76,108,235,128,181] && ix.length == 49)
    return ([owner, ← delegate m ix now.time], [])
  | [owner, m, p] =>
    if tag == [165,37,22,127,153,115,111,40] && ix.length == 16 then
      guard (shares r owner m p)
      let out ← internal owner m p slot n
      return ([owner,out.first,out.second], [out.log])
    guard (isolated r owner m p)
    if tag == [59,143,135,241,48,167,78,170] && ix.length == 8 then
      let (a, b) ← closeIsolated m p
      return ([owner,a,b], [])
    guard (tag == [32,128,119,131,82,186,232,187] && ix.length == 17 && read ix 16 1 ≤ 1)
    let out ← movePosition owner m p slot n (read ix 16 1 == 1)
    return ([owner,out.first,out.second], [out.log])
  | _ => none

theorem sharedIdentity {r : Runtime} {owner m d : Raw} (h : shares r owner m d) :
    owner.signer ∧ m.account.key ≠ d.account.key ∧ key m 10 = key d 10 ∧
    key m 42 = owner.account.key ∧ key d 42 = owner.account.key ∧ clear m := by
  simp [shares, margin] at h
  grind

theorem cashReadback (m : Raw) (cash seq : UInt64) (size : m.data.length = 1698) :
    let post := withWord (withWord m 83 cash) 101 seq
    word post 83 = cash ∧ word post 101 = seq ∧ word post 91 = word m 91 ∧
    read post.data 99 2 = read m.data 99 2 ∧ post.data.drop 109 = m.data.drop 109 := by
  let a := write64 m.data 83 cash
  have ha : a.length = 1698 := (length64 _ _ _ (by omega)).trans size
  have suffix (data : Bytes) (off : Nat) (x : UInt64) (h : off+8 ≤ data.length)
      (ht : off+8 ≤ 109) : (write64 data off x).drop 109 = data.drop 109 := by
    have he : (write64 data off x).drop (off+8) = data.drop (off+8) := by
      simpa only [width, write64] using (overwrite data (encode 8 x.toNat) off (by rw [width]; exact h)).2.2.2
    have hs := congrArg (List.drop (109 - (off+8))) he
    simpa only [List.drop_drop, Nat.add_sub_of_le ht] using hs
  simp only [withWord, word]
  rw [disjoint64 a 101 _ (by omega) 83 8 (by decide), read_write64 m.data 83 _ (by omega),
    read_write64 a 101 _ (by omega), disjoint64 a 101 _ (by omega) 91 8 (by decide),
    disjoint64 m.data 83 _ (by omega) 91 8 (by decide), disjoint64 a 101 _ (by omega) 99 2 (by decide),
    disjoint64 m.data 83 _ (by omega) 99 2 (by decide), suffix a _ _ (by omega) (by decide),
    suffix m.data _ _ (by omega) (by decide)]
  simp

theorem internalExact {owner m d : Raw} {slot n : UInt64} {out : Change}
    (h : internal owner m d slot n = some out)
    (hm : m.data.length = 1698) (hd : d.data.length = 1698) :
    (word out.first 83).toNat + n.toNat = (word m 83).toNat ∧
    (word out.second 83).toNat = (word d 83).toNat + n.toNat ∧
    (word out.first 101).toNat = (word m 101).toNat + 1 ∧
    (word out.second 101).toNat = (word d 101).toNat + 1 ∧
    word out.first 91 = word m 91 ∧ word out.second 91 = word d 91 ∧
    out.first.data.drop 109 = m.data.drop 109 ∧ out.second.data.drop 109 = d.data.drop 109 := by
  simp [internal, Option.bind_eq_some_iff, Prod.exists] at h
  obtain ⟨l,r,hmove,a,ha,b,hb,rfl⟩ := h
  have h1 := cashReadback m l a hm
  have h2 := cashReadback d r b hd
  have h3 := Transfer.move_iff.mp hmove
  simp [h1.1,h2.1,h1.2.1,h2.2.1,Transfer.next_iff.mp ha,Transfer.next_iff.mp hb,
    h3.2.2.1,h3.2.2.2.1,h1.2.2.1,h2.2.2.1,h1.2.2.2.2,h2.2.2.2.2]

theorem delegate_iff {m post : Raw} {ix : Bytes} {now : Int} :
    delegate m ix now = some post ↔
      let k := BitVec.ofNat 256 (read ix 8 32)
      let t := signed ix 40 8
      let f := UInt8.ofNat (read ix 48 1)
      ((f = 0 ∧ k = 0 ∧ t = 0) ∨
        (0 < f ∧ f ≤ (if byte m 79 == 1 then 15 else 7) ∧ k ≠ 0 ∧ now < t)) ∧
      ∃ seq : UInt64, seq.toNat = (word m 101).toNat + 1 ∧
        post = {m with data := put (write64 m.data 101 seq) 109 (ix.drop 8)} := by
  simp [delegate, Option.bind_eq_some_iff, guard, Transfer.next_iff, permissions]
  grind


theorem delegateReadback {m post : Raw} {ix : Bytes} {now : Int}
    (ok : delegate m ix now = some post) (size : m.data.length = 1698) (len : ix.length = 49) :
    post.data.length = m.data.length ∧ post.data.take 101 = m.data.take 101 ∧
    (post.data.drop 109).take 41 = ix.drop 8 ∧ post.data.drop 150 = m.data.drop 150 ∧
    (word post 101).toNat = (word m 101).toNat + 1 := by
  obtain ⟨_,seq,hs,rfl⟩ := delegate_iff.mp ok
  let a := write64 m.data 101 seq
  have ha : a.length = 1698 := (length64 _ _ _ (by omega)).trans size
  have hx : (ix.drop 8).length = 41 := by simp [len]
  have hp := overwrite a (ix.drop 8) 109 (by omega)
  dsimp only at hp
  rw [hx] at hp
  have hq := overwrite m.data (encode 8 seq.toNat) 101 (by rw [width]; omega)
  dsimp only at hq
  rw [width] at hq
  have pre : a.take 101 = m.data.take 101 := hq.2.1
  have tail : a.drop 109 = m.data.drop 109 := hq.2.2.2
  have h150 := congrArg (List.drop 41) tail
  rw [List.drop_drop, List.drop_drop] at h150
  have cut (xs : Bytes) : (xs.take 109).take 101 = xs.take 101 := by rw [List.take_take]; rfl
  have sub (xs : Bytes) : read xs 101 8 = read (xs.take 109) 101 8 := by
    rw [Wire.read, Wire.read, List.drop_take, List.take_take]; rfl
  change (put a 109 (ix.drop 8)).length = _ ∧ _ ∧ _ ∧ _ ∧ _
  refine ⟨hp.1.trans (ha.trans size.symm), ?_, hp.2.2.1, hp.2.2.2.trans h150, ?_⟩
  · rw [← cut, hp.2.1, cut, pre]
  · simp only [word]
    rw [sub, hp.2.1, ← sub, read_write64 _ _ _ (by omega)]
    simpa only [word, UInt64.ofNat_toNat] using hs

theorem internal_iff {owner m d : Raw} {slot n : UInt64} {out : Change} :
    internal owner m d slot n = some out ↔
    ∃ l r a b : UInt64,
      (0 < n.toNat ∧ (word m 83).toNat ≤ Custody.limit.toNat ∧
       l.toNat + n.toNat = (word m 83).toNat ∧ r.toNat = (word d 83).toNat + n.toNat ∧
       r.toNat ≤ Custody.limit.toNat) ∧
      a.toNat = (word m 101).toNat + 1 ∧ b.toNat = (word d 101).toNat + 1 ∧
      out = ⟨withWord (withWord m 83 l) 101 a, withWord (withWord d 83 r) 101 b,
        movement ⟨7,key m 10,slot,a,3,owner.account.key,m.account.key,d.account.key,n,l,r⟩⟩ := by
  simp [internal, Option.bind_eq_some_iff, Prod.exists, Transfer.move_iff, Transfer.next_iff]
  grind

theorem isolated_iff {owner m p : Raw} {slot n : UInt64} {into : Bool} {out : Change} :
    movePosition owner m p slot n into = some out ↔
    clear m ∧ flat p ∧
    ∃ l r seq : UInt64,
      (0 < n.toNat ∧ (if into then word m 83 else word p 45).toNat ≤ Custody.limit.toNat ∧
       l.toNat + n.toNat = (if into then word m 83 else word p 45).toNat ∧
       r.toNat = (if into then word p 45 else word m 83).toNat + n.toNat ∧
       r.toNat ≤ Custody.limit.toNat) ∧
      seq.toNat = (word m 101).toNat + 1 ∧
      out = ⟨withWord (withWord m 83 (if into then l else r)) 101 seq,
        withWord p 45 (if into then r else l),
        movement ⟨7,key m 10,slot,seq,2,owner.account.key,
          if into then m.account.key else p.account.key, if into then p.account.key else m.account.key,
          n,l,r⟩⟩ := by
  simp [movePosition, Option.bind_eq_some_iff, Prod.exists, guard, Transfer.move_iff, Transfer.next_iff]
  grind

theorem isolatedExact {owner m p : Raw} {slot n : UInt64} {into : Bool} {out : Change}
    (h : movePosition owner m p slot n into = some out)
    (hm : m.data.length = 1698) (hp : p.data.length = 157) :
    (word out.first 83).toNat + (word out.second 45).toNat =
      (word m 83).toNat + (word p 45).toNat ∧
    (word out.first 101).toNat = (word m 101).toNat + 1 ∧
    word out.first 91 = word m 91 ∧ out.first.data.drop 109 = m.data.drop 109 ∧
    out.second.data.take 45 = p.data.take 45 ∧ out.second.data.drop 53 = p.data.drop 53 := by
  obtain ⟨_,_,l,r,seq,hmove,hs,rfl⟩ := isolated_iff.mp h
  have pay := cashReadback m (if into then l else r) seq hm
  let x := if into then r else l
  have hw : word (withWord p 45 x) 45 = x := by
    simp [word, withWord, read_write64 _ _ _ (by omega : 45 + 8 ≤ p.data.length)]
  have bounds := overwrite p.data (encode 8 x.toNat) 45 (by rw [width]; omega)
  dsimp only at bounds
  rw [width] at bounds
  refine ⟨?_, ?_,pay.2.2.1,pay.2.2.2.2,bounds.2.1,bounds.2.2.2⟩
  · unfold x at hw
    simp only [pay.1, hw]
    cases into <;> simp at hmove ⊢ <;> omega
  · simp only [pay.2.1, hs]

end Venue.Owner
