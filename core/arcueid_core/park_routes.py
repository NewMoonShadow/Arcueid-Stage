"""Original alternate beats. Only validated player actions enter this resolver."""
from copy import deepcopy

OPTIONS = {
    'park_09': ('mediate', '主动调停，请两人先听你解释', '你们先别争，让我把今晚的事说清楚'),
    'park_24': ('intervene', '在她证明力量前出声制止', '爱尔奎特，住手，不需要证明给谁看'),
    'park_31': ('truce', '请求双方暂时停战', '今晚先停手，罗亚的事我们一起想办法'),
}


def with_choices(cue):
    cue = deepcopy(cue)
    cue['free_route'] = True
    if cue['id'] not in OPTIONS:
        return cue
    action, label, example = OPTIONS[cue['id']]
    card = cue['conversation']
    card['choices'].append(dict(id=action, label=label, example=example))
    hint = card['player_hint']
    hint['conditions'].append(dict(action=action, meaning=label, example=example))
    hint['goal'] += '，或' + label
    hint['next_label'] = '依你的选择和此前立场而定'
    return cue


def stance(decisions):
    return tuple(decisions.get(key, {}).get('choice', '') for key in ('D1','D2','M','D3'))


def direction(cue, decisions):
    extra = OPTIONS.get(cue['id'])
    rule = (f'玩家明确要求{extra[1]}时，使用action、explicit、complete、{extra[0]}，'
            '证据逐字摘自当轮。疑问、否定、假设和转述不能触发。') if extra else ''
    return ('\n当前为自由演绎。此前同行、感情、调停、搭档选择分别为' + str(stance(decisions)) +
            '。保持角色立场，先回应眼前的话，后果由系统演出，不要替玩家决定或宣布结果。' + rule)


def beat(actor, text, jp='', shot='', expression='serious'):
    return dict(kind='adaptation', source='自由演绎', speaker=actor, text=text,
                tts_text=jp, shot=shot, expression=expression)


def resolve(result, decisions):
    cue, action = result['cue_id'], result['action']
    walk, feelings, mediation, bond = stance(decisions)
    honest = feelings == 'affection'
    heard = mediation == 'mediate'
    trust = int(heard) + int(walk in ('together', 'explain')) + int(honest)
    lines = []
    ending = ''
    if cue == 'park_02' and action in ('distance', 'together'):
        result['next_cue_id'] = 'park_04'
        lines.append(beat('narrator', '学姐先拐过街角。隔着半条街，仍能听到她的脚步声。' if action == 'distance'
                          else '走过最后一个路口时，学姐放慢了脚步。两串脚步声渐渐重在一起。', shot='street'))
    elif cue == 'park_05' and action in ('affection', 'uncertain', 'private'):
        lines.append(beat('narrator', {
            'affection':'学姐低头看着喷泉。水声盖过了她那一声很轻的叹息。',
            'private':'学姐收回了视线，没有再追问。',
            'uncertain':'学姐像是想说点什么，最后只是朝我摇了摇头。'
        }[action], shot='fountain'))
    elif cue == 'park_09' and action == 'mediate':
        result['branch_id'] = 'M'
        result['next_cue_id'] = 'park_19' if trust else 'park_14'
        lines.append(beat('ciel', '好。我听你说完。' if trust else '我能等。她呢？',
                          'いいでしょう。最後まで聞きます。' if trust else '私は待てます。彼女は？', 'ciel'))
        lines.append(beat('narrator', '等我把来意说完，爱尔奎特才转向学姐。' if trust else
                          '爱尔奎特没有回答。两人的目光又撞在了一起。', shot='moon'))
    elif cue == 'park_23' and action in ('protect','partner','autonomy'):
        lines.append(beat('narrator', {
            'protect':'学姐朝我迈了半步，又停住了。爱尔奎特看见了这个动作。',
            'partner':'听见“搭档”两个字，她紧绷的肩膀松了一瞬。',
            'autonomy':'她伸到一半的手停在空中，慢慢收了回去。'
        }[action], shot='arcueid'))
    elif cue == 'park_24' and action == 'intervene':
        if bond == 'autonomy' or (bond == 'partner' and (honest or heard)) or (bond == 'protect' and heard):
            ending = {'autonomy':'choice', 'partner':'promise', 'protect':'distance'}[bond]
            text, jp = {
                'choice':('那就由你选吧。我在这里等。','じゃあ、あなたが選んで。ここで待ってる。'),
                'promise':('说好了哦。明天，你也要来。','約束よ。明日も来てね。'),
                'distance':('好。今天我不碰她。','いいわ。今日は彼女に手を出さない。')
            }[ending]
            lines.extend([beat('arcueid', text, jp, 'arcueid', 'smile' if ending == 'promise' else 'serious'),
                          beat('narrator','她放下指尖。月光落在水面上，碎成一圈圈银色的涟漪。',shot='fountain')])
        else:
            lines.append(beat('arcueid','你还没明白。我只给你看一次。','まだ分からないのね。一度だけ見せてあげる。','arcueid'))
    elif cue == 'park_31' and action == 'truce':
        if trust >= 2 or (heard and bond == 'protect'):
            ending = 'dawn'
            lines.extend([beat('ciel','只到天亮。到时候，我要听到你的答案。','夜明けまでです。その時は答えを聞かせてください。','ciel_blood'),
                          beat('arcueid','天亮之前，谁都不许反悔。','夜が明けるまで、気を変えないでね。','arc_blood'),
                          beat('narrator','夜风掠过树梢。许久，我才听见喷泉重新落下的声音。',shot='moon')])
        else:
            lines.append(beat('ciel','太迟了。快退后！','もう遅いです。下がって！','ciel_blood','surprised'))
    if lines:
        if cue == 'park_05':
            lines.append(beat('ciel','不过，在这里被她看见的话……','でも、ここで彼女に見られたら……','ciel'))
        result['outro'] = lines
    if ending:
        result.update(ending=ending, next_cue_id='')



def skipped(decisions):
    walk, feelings, mediation, _ = stance(decisions)
    omitted = {'park_03'} if walk in ('distance', 'together') else set()
    if mediation == 'mediate':
        stop = 19 if walk in ('together', 'explain') or feelings == 'affection' else 14
        omitted.update(f'park_{i:02d}' for i in range(10, stop))
    return omitted
