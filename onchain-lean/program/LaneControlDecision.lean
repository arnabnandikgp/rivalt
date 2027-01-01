import LaneControlRule

namespace Program.LaneControlDecision
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneControlRule (Env bound invoke attempt producer signer target roles reject committed)
open LaneControlWire (payload)
open MakerManageRule (authority valid changed configured)
open LaneControlDepth (advance)
variable {e : Env} {o r l c p d b : Raw} {msg : Bytes}

def Caller (e : Env) (o r l c p d b : Raw) (msg : Bytes) :=
  msg.take 8 = LaneControlWire.selector ∧ 493 ≤ msg.length ∧
  ((roles o r l c p d b).map (·.account.key)).Nodup ∧
  o.signer = true ∧ l.account.writable = true ∧ b.account.writable = true ∧
  FirmWriteRule.records e.clearing.env r l = true ∧ FirmWriteRule.registered e.clearing.env o r l = true ∧
  key r 110 = p.account.key ∧ key r 142 = d.account.key ∧ key l 78 = b.account.key ∧
  (e.clearing.find (LaneControlRule.seeds l)).map Prod.fst = some c.account.key ∧
  ProducerRule.check p d (key r 174) = none ∧ LaneControlDepth.clear l msg

def Callee (e : Env) (o c p b : Raw) (msg : Bytes) :=
  authority (producer e p.account.key) (signer o) (signer c) (target b) = true ∧
  valid (producer e p.account.key) (target b) (payload msg) = true

def Last (r l b : Raw) := LaneControlBook.linked r l (target b) ∧ LaneControlDepth.room l

theorem caller : bound e o r l c p d b msg = true ↔ Caller e o r l c p d b msg := by
  simp only [bound,Caller,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,Option.isNone_iff_eq_none,and_assoc]

theorem readback : LaneControlRule.check r l b msg = true ↔ LaneControlBook.verified r l b msg := by
  simp only [LaneControlRule.check,LaneControlBook.verified,LaneControlBook.linked,
    Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,Bool.not_eq_true',and_assoc]

theorem call (wide : 493 ≤ msg.length) :
    invoke e o c p b msg = if authority (producer e p.account.key) (signer o) (signer c) (target b) &&
        valid (producer e p.account.key) (target b) (payload msg) then
      some ([signer o,signer c,changed (target b) (payload msg)],[configured (target b) (payload msg)])
    else none := by
  have wire := LaneControlWire.map wide
  simp only [invoke,MakerManageRule.execute,wire.tag,wire.length,beq_self_eq_true,
    show decide (485 ≤ 485) = true by decide,Bool.true_and]

theorem last (wide : 493 ≤ msg.length) (ok : Callee e o c p b msg) :
    (LaneControlRule.check r l (changed (target b) (payload msg)) msg &&
      decide (LaneControlDepth.room l)) = true ↔ Last r l b := by
  rw [Bool.and_eq_true,readback,decide_eq_true_eq,
    LaneControlBook.readback wide (MakerManageRule.size ok.1) ok.2]
  rfl

def receipt (o r l c p d b : Raw) (msg : Bytes) :=
  let y := changed (target b) (payload msg)
  let events := [configured (target b) (payload msg)]
  (⟨roles o r (advance l) c p d {b with data := y.data},true,events,true⟩ : LaneControlRule.Receipt)

theorem decision :
    (attempt e msg (roles o r l c p d b)).success = true ↔
    Caller e o r l c p d b msg ∧ Callee e o c p b msg ∧ Last r l b := by
  rw [← caller]
  by_cases a : bound e o r l c p d b msg = true
  · have wide := (caller.mp a).2.1
    have eq := call (e:=e) (o:=o) (c:=c) (p:=p) (b:=b) wide
    simp only [Bool.and_eq_true] at eq
    split at eq
    · rename_i ok
      have good : Callee e o c p b msg := ok
      have result := last (r:=r) (l:=l) wide good
      simp only [roles,attempt,a,ite_true,eq,good,true_and]
      split
      · next yes => exact ⟨fun _ => result.mp yes,fun _ => rfl⟩
      · next no => exact iff_of_false Bool.false_ne_true (mt result.mpr no)
    · rename_i no
      have bad : ¬Callee e o c p b msg := no
      simp only [roles,attempt,a,ite_true,eq,reject,Bool.false_eq_true,bad,false_and,and_false]
  · simp only [roles,attempt,a,ite_false,reject,false_and,Bool.false_eq_true]

theorem first (no : ¬Caller e o r l c p d b msg) :
    attempt e msg (roles o r l c p d b) = reject (roles o r l c p d b) false [] := by
  simp only [attempt,roles,mt caller.mp no,Bool.false_eq_true,ite_false]

theorem producerRefused (yes : Caller e o r l c p d b msg) (no : ¬Callee e o c p b msg) :
    attempt e msg (roles o r l c p d b) = reject (roles o r l c p d b) true [] := by
  have eq := call (e:=e) (o:=o) (c:=c) (p:=p) (b:=b) yes.2.1
  unfold Callee at no
  simp only [Bool.and_eq_true,no,ite_false] at eq
  simp only [attempt,roles,caller.mpr yes,ite_true,eq]

theorem after (yes : Caller e o r l c p d b msg) (ok : Callee e o c p b msg) :
    attempt e msg (roles o r l c p d b) =
    if LaneControlRule.check r l (changed (target b) (payload msg)) msg && decide (LaneControlDepth.room l)
    then receipt o r l c p d b msg
    else reject (roles o r l c p d b) true [configured (target b) (payload msg)] := by
  have eq := call (e:=e) (o:=o) (c:=c) (p:=p) (b:=b) yes.2.1
  simp only [ok.1,ok.2,Bool.true_and,ite_true] at eq
  simp only [attempt,roles,caller.mpr yes,ite_true,eq]
  rfl

theorem rollback (no : (attempt e msg (roles o r l c p d b)).success = false) :
    (attempt e msg (roles o r l c p d b)).rows = roles o r l c p d b ∧
    committed (attempt e msg (roles o r l c p d b)) = [] := by
  refine ⟨?_,by simp [LaneControlRule.committed,no]⟩
  by_cases send : Caller e o r l c p d b msg
  · by_cases done : Callee e o c p b msg
    · rw [after send done] at no ⊢
      split at no
      · contradiction
      · next h => split <;> first | contradiction | rfl
    · rw [producerRefused send done];rfl
  · rw [first send];rfl

theorem provisional (send : Caller e o r l c p d b msg) (done : Callee e o c p b msg)
    (bad : ¬Last r l b) :
    attempt e msg (roles o r l c p d b) =
      reject (roles o r l c p d b) true [configured (target b) (payload msg)] := by
  rw [after send done]
  split
  · next y => exact False.elim (bad ((last send.2.1 done).mp y))
  · rfl

theorem success (yes : (attempt e msg (roles o r l c p d b)).success = true) :
    attempt e msg (roles o r l c p d b) = receipt o r l c p d b msg := by
  obtain ⟨send,ok,endGood⟩ := decision.mp yes
  rw [after send ok]
  split
  · rfl
  · next no => exact False.elim (no ((last send.2.1 ok).mpr endGood))

end Program.LaneControlDecision
